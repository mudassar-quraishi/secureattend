package com.secureattend.admin

import com.secureattend.common.entity.Course
import com.secureattend.common.entity.PasswordResetToken
import com.secureattend.common.entity.User
import com.secureattend.common.entity.UserRole
import com.secureattend.common.entity.UserStatus
import com.secureattend.common.exception.ValidationException
import com.secureattend.common.repository.PasswordResetTokenRepository
import com.secureattend.common.repository.UserRepository
import com.secureattend.config.SecureAttendProperties
import com.secureattend.notification.EmailService
import org.apache.poi.ss.usermodel.DataFormatter
import org.apache.poi.ss.usermodel.FillPatternType
import org.apache.poi.ss.usermodel.IndexedColors
import org.apache.poi.ss.usermodel.WorkbookFactory
import org.apache.poi.xssf.usermodel.XSSFWorkbook
import org.springframework.security.crypto.password.PasswordEncoder
import org.springframework.stereotype.Service
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.nio.charset.StandardCharsets
import java.security.MessageDigest
import java.security.SecureRandom
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Base64

data class ImportRowError(
    val rowNumber: Int,
    val email: String?,
    val message: String
)

data class BulkImportResult(
    val role: UserRole,
    val totalRows: Int,
    val createdCount: Int,
    val skippedCount: Int,
    val inviteEmailsQueued: Int = 0,
    val errors: List<ImportRowError>
)

@Service
class ExcelImportExportService(
    private val userRepository: UserRepository,
    private val passwordResetTokenRepository: PasswordResetTokenRepository,
    private val emailService: EmailService,
    private val passwordEncoder: PasswordEncoder,
    private val props: SecureAttendProperties
) {
    private val dataFormatter = DataFormatter()
    private val secureRandom = SecureRandom()
    private val emailRegex = Regex("^[A-Za-z0-9+_.-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$")
    private val usernameRegex = Regex("^[a-zA-Z0-9_]{3,30}$")
    private val rollNoRegex = Regex("^[0-9]+$")
    private val employeeIdRegex = Regex("^[A-Za-z0-9][A-Za-z0-9._/-]{1,49}$")

    /**
     * Generates a ready-to-fill .xlsx template for Student or Faculty onboarding.
     */
    fun generateImportTemplate(role: UserRole): ByteArray {
        val domainHint = props.auth.domainList().firstOrNull() ?: "@kiet.edu"
        val headers: List<String>
        val sampleRows: List<List<String>>
        val guideRows: List<List<String>>

        if (role == UserRole.STUDENT) {
            headers = listOf("fullName", "email", "username", "password", "rollNo", "branch", "section", "year", "semester", "fatherName")
            sampleRows = listOf(
                listOf("Aarav Sharma", "aarav.2301$domainHint", "aarav_2301", "Student@1234", "2300290100001", "CSE", "A", "3", "5", "Rajesh Sharma"),
                listOf("Priya Nair", "priya.2302$domainHint", "priya_2302", "Student@1234", "2300290100002", "CSE-AIML", "B", "3", "5", "Suresh Nair")
            )
            guideRows = listOf(
                listOf("fullName", "Required", "Student full name"),
                listOf("email", "Required", "Unique institutional email ($domainHint)"),
                listOf("username", "Optional", "3-30 chars (letters, numbers, underscore)"),
                listOf("password", "Optional", "Min 8 chars — leave blank to let user set via emailed link"),
                listOf("rollNo", "Optional (Recommended)", "Numeric university roll number"),
                listOf("branch", "Optional (Recommended)", "e.g. CSE, CSE-AIML, IT, ECE, MCA"),
                listOf("section", "Optional", "e.g. A, B, C"),
                listOf("year", "Optional (Recommended)", "Integer 1..4"),
                listOf("semester", "Optional", "Integer 1..8"),
                listOf("fatherName", "Optional", "Father / Guardian name")
            )
        } else {
            headers = listOf("fullName", "email", "username", "password", "employeeId", "branch")
            sampleRows = listOf(
                listOf("Dr. Meera Singh", "meera.singh$domainHint", "dr_meera", "Faculty@1234", "EMP-2001", "CSE"),
                listOf("Prof. Rohan Verma", "rohan.verma$domainHint", "prof_rohan", "Faculty@1234", "EMP-2002", "CSE-AIML")
            )
            guideRows = listOf(
                listOf("fullName", "Required", "Faculty full name"),
                listOf("email", "Required", "Unique institutional email ($domainHint)"),
                listOf("username", "Optional", "3-30 chars (letters, numbers, underscore)"),
                listOf("password", "Optional", "Min 8 chars — leave blank to let user set via emailed link"),
                listOf("employeeId", "Optional (Recommended)", "College-assigned Employee ID (e.g. EMP-2001)"),
                listOf("branch", "Optional (Recommended)", "Department / Branch (e.g. CSE, IT)")
            )
        }

        XSSFWorkbook().use { wb ->
            val headerStyle = wb.createCellStyle().apply {
                fillForegroundColor = IndexedColors.DARK_BLUE.index
                fillPattern = FillPatternType.SOLID_FOREGROUND
                val font = wb.createFont().apply {
                    bold = true
                    color = IndexedColors.WHITE.index
                }
                setFont(font)
            }

            val dataSheet = wb.createSheet(if (role == UserRole.STUDENT) "Students" else "Faculty")
            val headerRow = dataSheet.createRow(0)
            headers.forEachIndexed { idx, col ->
                headerRow.createCell(idx).apply {
                    setCellValue(col)
                    cellStyle = headerStyle
                }
            }
            sampleRows.forEachIndexed { rIdx, rowVals ->
                val row = dataSheet.createRow(rIdx + 1)
                rowVals.forEachIndexed { cIdx, v -> row.createCell(cIdx).setCellValue(v) }
            }
            headers.indices.forEach { dataSheet.autoSizeColumn(it) }

            val guideSheet = wb.createSheet("Instructions")
            val gHead = guideSheet.createRow(0)
            listOf("Column", "Requirement", "Notes").forEachIndexed { idx, title ->
                gHead.createCell(idx).apply {
                    setCellValue(title)
                    cellStyle = headerStyle
                }
            }
            guideRows.forEachIndexed { idx, rVals ->
                val r = guideSheet.createRow(idx + 1)
                rVals.forEachIndexed { cIdx, v -> r.createCell(cIdx).setCellValue(v) }
            }
            (0..2).forEach { guideSheet.autoSizeColumn(it) }

            val out = ByteArrayOutputStream()
            wb.write(out)
            return out.toByteArray()
        }
    }

    /**
     * Imports Student or Faculty accounts from .xlsx, .xls, or .csv.
     * Validates each row independently and skips invalid/duplicate entries with clear row errors.
     */
    fun importUsers(
        bytes: ByteArray,
        filename: String,
        role: UserRole,
        defaultPassword: String?
    ): BulkImportResult {
        if (role == UserRole.ADMIN) {
            throw ValidationException("role", "Excel bulk import is supported for STUDENT and FACULTY roles only")
        }

        val normalizedDefaultPass = defaultPassword?.trim()?.takeIf { it.isNotEmpty() }
        if (normalizedDefaultPass != null && normalizedDefaultPass.length < 8) {
            throw ValidationException("defaultPassword", "Default password must be at least 8 characters")
        }

        val rows = parseRows(bytes, filename)
        if (rows.isEmpty()) {
            throw ValidationException("file", "Uploaded file has no data rows")
        }

        val allowedDomains = props.auth.domainList()
        val seenEmails = mutableSetOf<String>()
        val seenUsernames = mutableSetOf<String>()
        val seenEmployeeIds = mutableSetOf<String>()
        val errors = mutableListOf<ImportRowError>()
        val toSave = mutableListOf<User>()

        for ((idx, rowMap) in rows) {
            val email = rowMap.value("email", "emailaddress", "collegeemail")?.lowercase()
            val fullName = rowMap.value("fullname", "name", "studentname", "facultyname")
            val username = rowMap.value("username", "user")?.lowercase()
            val password = rowMap.value("password", "pass") ?: normalizedDefaultPass
            val branch = rowMap.value("branch", "department", "dept")?.uppercase()
            val section = rowMap.value("section", "sec")?.uppercase()
            val rollNo = rowMap.value("rollno", "rollnumber", "roll")
            val employeeId = rowMap.value("employeeid", "empid", "eid", "employeecode", "staffid")
            val fatherName = rowMap.value("fathername", "guardianname", "father")
            val yearRaw = rowMap.value("year", "studyyear", "academicyear")
            val semesterRaw = rowMap.value("semester", "sem")

            val rowError = validateImportRow(
                email = email,
                fullName = fullName,
                username = username,
                password = password,
                rollNo = rollNo,
                employeeId = employeeId,
                yearRaw = yearRaw,
                semesterRaw = semesterRaw,
                role = role,
                allowedDomains = allowedDomains,
                seenEmails = seenEmails,
                seenUsernames = seenUsernames,
                seenEmployeeIds = seenEmployeeIds
            )

            if (rowError != null) {
                errors += ImportRowError(rowNumber = idx, email = email, message = rowError)
                continue
            }

            val validEmail = email!!
            val parsedYear = yearRaw?.toIntOrNull()
            val parsedSem = semesterRaw?.toIntOrNull()
            seenEmails += validEmail
            if (username != null) seenUsernames += username
            if (role == UserRole.FACULTY && employeeId != null) seenEmployeeIds += employeeId.lowercase()

            val rawPassword = password ?: generateRandomToken()
            toSave += User(
                email = validEmail,
                username = username,
                passwordHash = passwordEncoder.encode(rawPassword),
                fullName = fullName!!,
                role = role,
                status = UserStatus.ACTIVE,
                branch = branch,
                section = if (role == UserRole.STUDENT) section else null,
                rollNo = if (role == UserRole.STUDENT) rollNo else null,
                fatherName = if (role == UserRole.STUDENT) fatherName else null,
                employeeId = if (role == UserRole.FACULTY) employeeId else null,
                year = if (role == UserRole.STUDENT) parsedYear else null,
                semester = if (role == UserRole.STUDENT) parsedSem else null
            )
        }

        var inviteEmailsQueued = 0
        if (toSave.isNotEmpty()) {
            val savedUsers = userRepository.saveAll(toSave)
            val now = Instant.now()
            val expiresAt = now.plus(Duration.ofHours(props.email.inviteTokenExpiryHours))
            for (createdUser in savedUsers) {
                val userId = createdUser.id ?: continue
                val rawToken = generateRandomToken()
                passwordResetTokenRepository.save(
                    PasswordResetToken(
                        userId = userId,
                        tokenHash = sha256Hex(rawToken),
                        expiresAt = expiresAt
                    )
                )
                if (emailService.sendAccountInviteEmail(createdUser, rawToken)) {
                    inviteEmailsQueued++
                }
            }
        }

        return BulkImportResult(
            role = role,
            totalRows = rows.size,
            createdCount = toSave.size,
            skippedCount = errors.size,
            inviteEmailsQueued = inviteEmailsQueued,
            errors = errors
        )
    }

    private fun generateRandomToken(): String {
        val rawBytes = ByteArray(32)
        secureRandom.nextBytes(rawBytes)
        return Base64.getUrlEncoder().withoutPadding().encodeToString(rawBytes)
    }

    private fun sha256Hex(value: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(value.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
    }

    /**
     * Generates an .xlsx attendance register workbook for a course.
     */
    fun generateCourseAttendanceWorkbook(
        course: Course,
        matrix: CourseAttendanceMatrixResponse
    ): ByteArray {
        val formatter = DateTimeFormatter.ofPattern("dd-MMM HH:mm")
            .withZone(ZoneId.of(props.anomaly.timezone))

        XSSFWorkbook().use { wb ->
            val sheet = wb.createSheet("Attendance_${course.code}")
            val headerStyle = wb.createCellStyle().apply {
                fillForegroundColor = IndexedColors.DARK_BLUE.index
                fillPattern = FillPatternType.SOLID_FOREGROUND
                setFont(wb.createFont().apply {
                    bold = true
                    color = IndexedColors.WHITE.index
                })
            }

            val headerRow = sheet.createRow(0)
            val cols = mutableListOf("Roll No", "Student Name", "Email", "Branch")
            matrix.sessions.forEach { cols += formatter.format(it.startedAt) }
            cols.addAll(listOf("Attended", "Total", "Percentage %"))

            cols.forEachIndexed { idx, title ->
                headerRow.createCell(idx).apply {
                    setCellValue(title)
                    cellStyle = headerStyle
                }
            }

            matrix.students.forEachIndexed { rIdx, st ->
                val row = sheet.createRow(rIdx + 1)
                var c = 0
                row.createCell(c++).setCellValue(st.rollNo ?: "—")
                row.createCell(c++).setCellValue(st.fullName)
                row.createCell(c++).setCellValue(st.email)
                row.createCell(c++).setCellValue(st.branch ?: "—")
                st.marks.forEach { mark -> row.createCell(c++).setCellValue(mark) }
                row.createCell(c++).setCellValue(st.attendedCount.toDouble())
                row.createCell(c++).setCellValue(st.totalSessions.toDouble())
                row.createCell(c).setCellValue(st.attendancePercentage)
            }

            for (i in cols.indices) {
                sheet.autoSizeColumn(i)
            }

            val out = ByteArrayOutputStream()
            wb.write(out)
            return out.toByteArray()
        }
    }

    /**
     * Generates an .xlsx shortage report for students below the attendance threshold.
     */
    fun generateShortagesWorkbook(shortages: List<ShortageReportItem>, threshold: Double): ByteArray {
        XSSFWorkbook().use { wb ->
            val sheet = wb.createSheet("Shortages_Below_${threshold.toInt()}pct")
            val headerStyle = wb.createCellStyle().apply {
                fillForegroundColor = IndexedColors.DARK_RED.index
                fillPattern = FillPatternType.SOLID_FOREGROUND
                setFont(wb.createFont().apply {
                    bold = true
                    color = IndexedColors.WHITE.index
                })
            }

            val headers = listOf("Roll No", "Student Name", "Email", "Branch", "Course Code", "Course Name", "Attended", "Total Sessions", "Attendance %")
            val hRow = sheet.createRow(0)
            headers.forEachIndexed { idx, h ->
                hRow.createCell(idx).apply {
                    setCellValue(h)
                    cellStyle = headerStyle
                }
            }

            shortages.forEachIndexed { idx, item ->
                val r = sheet.createRow(idx + 1)
                r.createCell(0).setCellValue(item.rollNo ?: "—")
                r.createCell(1).setCellValue(item.studentName)
                r.createCell(2).setCellValue(item.studentEmail)
                r.createCell(3).setCellValue(item.branch ?: "—")
                r.createCell(4).setCellValue(item.courseCode)
                r.createCell(5).setCellValue(item.courseName)
                r.createCell(6).setCellValue(item.attendedCount.toDouble())
                r.createCell(7).setCellValue(item.totalSessions.toDouble())
                r.createCell(8).setCellValue(item.attendancePercentage)
            }

            for (i in headers.indices) {
                sheet.autoSizeColumn(i)
            }

            val out = ByteArrayOutputStream()
            wb.write(out)
            return out.toByteArray()
        }
    }

    private fun validateImportRow(
        email: String?,
        fullName: String?,
        username: String?,
        password: String?,
        rollNo: String?,
        employeeId: String?,
        yearRaw: String?,
        semesterRaw: String?,
        role: UserRole,
        allowedDomains: List<String>,
        seenEmails: Set<String>,
        seenUsernames: Set<String>,
        seenEmployeeIds: Set<String>
    ): String? {
        if (fullName.isNullOrBlank()) return "Full name is required"
        if (email.isNullOrBlank() || !emailRegex.matches(email)) return "Valid email is required"
        if (allowedDomains.isNotEmpty() && allowedDomains.none { email.endsWith(it) }) {
            return "Email must end with ${allowedDomains.joinToString(" or ")}"
        }
        if (seenEmails.contains(email) || userRepository.existsByEmail(email)) {
            return "Duplicate email already registered"
        }
        if (username != null) {
            if (!usernameRegex.matches(username)) return "Username must be 3-30 alphanumeric/underscore characters"
            if (seenUsernames.contains(username) || userRepository.existsByUsername(username)) {
                return "Duplicate username already taken"
            }
        }
        if (!password.isNullOrBlank() && password.length < 8) {
            return "Password must be at least 8 characters"
        }
        if (role == UserRole.STUDENT) {
            if (rollNo != null && !rollNoRegex.matches(rollNo)) return "Roll number must contain digits only"
            if (yearRaw != null) {
                val yr = yearRaw.toIntOrNull() ?: return "Year must be an integer"
                if (yr !in 1..4) return "Year must be between 1 and 4"
            }
            if (semesterRaw != null) {
                val sem = semesterRaw.toIntOrNull() ?: return "Semester must be an integer"
                if (sem !in 1..12) return "Semester must be between 1 and 12"
            }
        } else if (role == UserRole.FACULTY && employeeId != null) {
            if (!employeeIdRegex.matches(employeeId)) {
                return "Employee ID must be 2-50 characters using letters, numbers, -, _, ., or /"
            }
            if (seenEmployeeIds.contains(employeeId.lowercase()) || userRepository.existsByEmployeeIdIgnoreCase(employeeId)) {
                return "Duplicate Employee ID already registered"
            }
        }
        return null
    }

    private fun parseRows(bytes: ByteArray, filename: String): List<Pair<Int, Map<String, String>>> {
        if (bytes.isEmpty()) throw ValidationException("file", "Uploaded file is empty")
        val lower = filename.lowercase()
        return if (lower.endsWith(".csv")) {
            parseCsv(bytes)
        } else {
            parseExcel(bytes)
        }
    }

    private fun parseExcel(bytes: ByteArray): List<Pair<Int, Map<String, String>>> {
        return try {
            WorkbookFactory.create(ByteArrayInputStream(bytes)).use { wb ->
                val sheet = wb.getSheetAt(0) ?: throw ValidationException("file", "Workbook has no sheets")
                val headerRow = sheet.getRow(sheet.firstRowNum)
                    ?: throw ValidationException("file", "Missing header row")

                val colNames = mutableMapOf<Int, String>()
                for (c in 0 until headerRow.lastCellNum.toInt()) {
                    val raw = dataFormatter.formatCellValue(headerRow.getCell(c)).normalizeHeader()
                    if (raw.isNotEmpty()) colNames[c] = raw
                }
                if (colNames.isEmpty()) throw ValidationException("file", "Header row is empty")

                val parsed = mutableListOf<Pair<Int, Map<String, String>>>()
                for (rIdx in (sheet.firstRowNum + 1)..sheet.lastRowNum) {
                    val row = sheet.getRow(rIdx) ?: continue
                    val map = mutableMapOf<String, String>()
                    var hasAny = false
                    for ((colIdx, key) in colNames) {
                        val value = dataFormatter.formatCellValue(row.getCell(colIdx)).trim()
                        if (value.isNotEmpty()) {
                            map[key] = value
                            hasAny = true
                        }
                    }
                    if (hasAny) {
                        parsed += (rIdx + 1) to map
                    }
                }
                parsed
            }
        } catch (ex: ValidationException) {
            throw ex
        } catch (ex: Exception) {
            throw ValidationException("file", "Could not read Excel file (.xlsx/.xls): ${ex.message}")
        }
    }

    private fun parseCsv(bytes: ByteArray): List<Pair<Int, Map<String, String>>> {
        val lines = String(bytes, StandardCharsets.UTF_8)
            .replace("\uFEFF", "")
            .lines()
            .filter { it.isNotBlank() }
        if (lines.size < 2) throw ValidationException("file", "CSV must contain a header row and at least one data row")

        val headers = splitCsvLine(lines.first()).map { it.normalizeHeader() }
        return lines.drop(1).mapIndexedNotNull { idx, line ->
            val values = splitCsvLine(line)
            val map = mutableMapOf<String, String>()
            headers.forEachIndexed { colIdx, key ->
                if (key.isNotEmpty() && colIdx < values.size) {
                    val v = values[colIdx].trim()
                    if (v.isNotEmpty()) map[key] = v
                }
            }
            if (map.isEmpty()) null else (idx + 2) to map
        }
    }

    private fun splitCsvLine(line: String): List<String> {
        val result = mutableListOf<String>()
        val current = StringBuilder()
        var inQuotes = false
        for (ch in line) {
            when {
                ch == '"' -> inQuotes = !inQuotes
                ch == ',' && !inQuotes -> {
                    result += current.toString()
                    current.clear()
                }
                else -> current.append(ch)
            }
        }
        result += current.toString()
        return result
    }

    private fun String.normalizeHeader(): String =
        lowercase().replace(Regex("[^a-z0-9]"), "")

    private fun Map<String, String>.value(vararg aliases: String): String? {
        for (alias in aliases) {
            val v = this[alias]
            if (!v.isNullOrBlank()) return v.trim()
        }
        return null
    }
}
