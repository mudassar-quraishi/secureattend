package com.secureattend.admin

import com.secureattend.common.entity.Course
import com.secureattend.common.entity.CourseEnrollment
import com.secureattend.common.entity.CourseEnrollmentId
import com.secureattend.common.entity.FacePhotoType
import com.secureattend.common.entity.ScanStatus
import com.secureattend.common.entity.SessionStatus
import com.secureattend.common.entity.User
import com.secureattend.common.entity.UserRole
import com.secureattend.common.entity.UserStatus
import com.secureattend.common.exception.ForbiddenException
import com.secureattend.common.exception.ResourceAlreadyExistsException
import com.secureattend.common.exception.ResourceNotFoundException
import com.secureattend.common.repository.AnomalyScanFeatureRepository
import com.secureattend.common.repository.CourseEnrollmentRepository
import com.secureattend.common.repository.CourseRepository
import com.secureattend.common.repository.DeviceRegistrationRepository
import com.secureattend.common.repository.FaceEmbeddingRepository
import com.secureattend.common.repository.FacePhotoRepository
import com.secureattend.common.repository.PasswordResetTokenRepository
import com.secureattend.common.repository.ProfileChangeRequestRepository
import com.secureattend.common.repository.ReviewQueueRepository
import com.secureattend.common.repository.ScanLayerResultRepository
import com.secureattend.common.repository.ScanRepository
import com.secureattend.common.repository.SessionRepository
import com.secureattend.common.repository.UserRepository
import com.secureattend.config.SecureAttendProperties
import com.secureattend.notification.EmailService
import jakarta.persistence.criteria.Predicate
import jakarta.validation.Valid
import jakarta.validation.constraints.Email
import jakarta.validation.constraints.NotBlank
import jakarta.validation.constraints.Size
import org.slf4j.LoggerFactory
import org.springframework.data.domain.Page
import org.springframework.data.domain.PageRequest
import org.springframework.data.jpa.domain.Specification
import org.springframework.http.ContentDisposition
import org.springframework.http.HttpHeaders
import org.springframework.http.HttpStatus
import org.springframework.http.MediaType
import org.springframework.http.ResponseEntity
import org.springframework.security.core.context.SecurityContextHolder
import org.springframework.security.crypto.password.PasswordEncoder
import org.springframework.transaction.annotation.Transactional
import org.springframework.web.bind.annotation.*
import org.springframework.web.multipart.MultipartFile
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import java.util.UUID
import kotlin.math.roundToInt

// ---- Course DTOs ----

data class CreateCourseRequest(
    @field:NotBlank val code: String,
    @field:NotBlank val name: String,
    val branch: String? = null,
    val year: Int? = null,
    val semester: Int? = null,
    val section: String? = null,
    val facultyId: UUID? = null,
    val clearFaculty: Boolean = false,
    val academicSession: String? = null,
    val courseType: String? = null,
    val credits: Int? = null,
    val isActive: Boolean = true
)

data class UpdateCourseRequest(
    val code: String? = null,
    val name: String? = null,
    val branch: String? = null,
    val year: Int? = null,
    val semester: Int? = null,
    val section: String? = null,
    val facultyId: UUID? = null,
    val clearFaculty: Boolean = false,
    val academicSession: String? = null,
    val courseType: String? = null,
    val credits: Int? = null,
    val isActive: Boolean? = null
)

data class CourseResponse(
    val id: UUID,
    val code: String,
    val name: String,
    val branch: String? = null,
    val year: Int? = null,
    val semester: Int? = null,
    val section: String? = null,
    val facultyId: UUID? = null,
    val facultyName: String? = null,
    val facultyEmail: String? = null,
    val academicSession: String? = null,
    val courseType: String? = null,
    val credits: Int? = null,
    val isActive: Boolean = true,
    val enrolledCount: Long = 0,
    val createdAt: Instant
)

data class EnrollStudentsRequest(
    val studentIds: List<UUID>
)

data class EnrollStudentsResponse(
    val enrolled: Int,
    val alreadyEnrolled: Int
)

data class EnrolledStudentResponse(
    val id: UUID,
    val fullName: String,
    val username: String? = null,
    val email: String,
    val rollNo: String? = null,
    val branch: String? = null,
    val section: String? = null,
    val year: Int? = null,
    val semester: Int? = null,
    val status: UserStatus,
    val enrolledAt: Instant
)

data class BulkEnrollPreviewResponse(
    val branch: String?,
    val year: Int? = null,
    val semester: Int? = null,
    val section: String? = null,
    val totalBranchStudents: Int,
    val alreadyEnrolledCount: Int,
    val newToEnrollCount: Int
)

data class BulkEnrollResponse(
    val enrolledCount: Int,
    val alreadyEnrolledCount: Int,
    val totalBranchStudents: Int,
    val branch: String?,
    val year: Int? = null,
    val semester: Int? = null,
    val section: String? = null
)

// ---- User DTOs ----

data class CreateUserRequest(
    @field:Email @field:NotBlank val email: String,
    val username: String? = null,
    @field:NotBlank @field:Size(min = 8) val password: String,
    @field:NotBlank val fullName: String,
    val role: UserRole,
    val branch: String? = null,
    val section: String? = null,
    val rollNo: String? = null,
    val fatherName: String? = null,
    val employeeId: String? = null,
    val year: Int? = null,
    val semester: Int? = null
)

data class UpdateUserRequest(
    val fullName: String? = null,
    val username: String? = null,
    val email: String? = null,
    val role: UserRole? = null,
    val branch: String? = null,
    val section: String? = null,
    val rollNo: String? = null,
    val fatherName: String? = null,
    val employeeId: String? = null,
    val year: Int? = null,
    val semester: Int? = null
)

data class UpdateUserStatusRequest(
    val status: UserStatus
)

data class UserListItem(
    val id: UUID,
    val email: String,
    val username: String? = null,
    val fullName: String,
    val role: UserRole,
    val status: UserStatus,
    val branch: String? = null,
    val section: String? = null,
    val rollNo: String? = null,
    val fatherName: String? = null,
    val employeeId: String? = null,
    val year: Int? = null,
    val semester: Int? = null,
    val createdAt: Instant,
    val faceEnrolled: Boolean? = null,
    val deviceRegistered: Boolean? = null,
    val profilePhotoVersion: Long? = null
)

data class ResetPasswordRequest(
    @field:NotBlank @field:Size(min = 8) val newPassword: String
)

data class DailyAttendancePoint(
    val date: String,
    val present: Long,
    val flagged: Long,
    val rejected: Long
)

data class AdminDashboardStats(
    val totalCourses: Long,
    val activeCourses: Long,
    val totalStudents: Long,
    val totalFaculty: Long,
    val totalAdmins: Long,
    val pendingApprovals: Long,
    val activeSessions: Long,
    val totalSessions: Long,
    val pendingReviews: Long,
    val weeklyTrend: List<DailyAttendancePoint>
)

data class MatrixSessionColumn(
    val sessionId: UUID,
    val startedAt: Instant,
    val status: SessionStatus
)

data class MatrixStudentRow(
    val studentId: UUID,
    val fullName: String,
    val email: String,
    val rollNo: String? = null,
    val branch: String? = null,
    val section: String? = null,
    val marks: List<String>,
    val attendedCount: Int,
    val totalSessions: Int,
    val attendancePercentage: Double
)

data class CourseAttendanceMatrixResponse(
    val courseId: UUID,
    val courseCode: String,
    val courseName: String,
    val branch: String? = null,
    val sessions: List<MatrixSessionColumn>,
    val students: List<MatrixStudentRow>
)

data class ShortageReportItem(
    val studentId: UUID,
    val studentName: String,
    val studentEmail: String,
    val rollNo: String? = null,
    val branch: String? = null,
    val courseId: UUID,
    val courseCode: String,
    val courseName: String,
    val attendedCount: Int,
    val totalSessions: Int,
    val attendancePercentage: Double
)

// ---- Controller ----

@RestController
@RequestMapping("/api/admin")
class AdminController(
    private val courseRepository: CourseRepository,
    private val courseEnrollmentRepository: CourseEnrollmentRepository,
    private val userRepository: UserRepository,
    private val faceEmbeddingRepository: FaceEmbeddingRepository,
    private val facePhotoRepository: FacePhotoRepository,
    private val anomalyScanFeatureRepository: AnomalyScanFeatureRepository,
    private val deviceRegistrationRepository: DeviceRegistrationRepository,
    private val sessionRepository: SessionRepository,
    private val scanRepository: ScanRepository,
    private val scanLayerResultRepository: ScanLayerResultRepository,
    private val reviewQueueRepository: ReviewQueueRepository,
    private val profileChangeRequestRepository: ProfileChangeRequestRepository,
    private val passwordResetTokenRepository: PasswordResetTokenRepository,
    private val excelImportExportService: ExcelImportExportService,
    private val emailService: EmailService,
    private val passwordEncoder: PasswordEncoder,
    private val props: SecureAttendProperties
) {
    private val log = LoggerFactory.getLogger(javaClass)
    private val employeeIdRegex = Regex("^[A-Za-z0-9][A-Za-z0-9._/-]{1,49}$")

    private fun currentUserId(): UUID =
        UUID.fromString(SecurityContextHolder.getContext().authentication.principal as String)

    private fun isCurrentAdmin(): Boolean =
        SecurityContextHolder.getContext().authentication.authorities.any { it.authority == "ROLE_ADMIN" }

    // ---- Course CRUD ----

    @PostMapping("/courses")
    @ResponseStatus(HttpStatus.CREATED)
    fun createCourse(@Valid @RequestBody request: CreateCourseRequest): CourseResponse {
        val normalizedCode = request.code.trim().uppercase()
        if (courseRepository.existsByCode(normalizedCode)) {
            throw ResourceAlreadyExistsException("Course", normalizedCode)
        }

        if (request.facultyId != null) {
            val faculty = userRepository.findById(request.facultyId).orElseThrow {
                ResourceNotFoundException("Faculty", request.facultyId.toString())
            }
            if (faculty.role != UserRole.FACULTY && faculty.role != UserRole.ADMIN) {
                throw com.secureattend.common.exception.ValidationException("facultyId", "Assigned user must have FACULTY role")
            }
        }

        val course = courseRepository.save(
            Course(
                code = normalizedCode,
                name = request.name.trim(),
                branch = request.branch?.trim(),
                year = request.year,
                semester = request.semester,
                section = request.section?.trim()?.uppercase()?.takeIf { it.isNotEmpty() },
                facultyId = request.facultyId,
                academicSession = request.academicSession?.trim(),
                courseType = request.courseType?.trim()?.uppercase(),
                credits = request.credits,
                isActive = request.isActive,
                createdBy = currentUserId()
            )
        )

        log.info("Course created: {} ({}) with faculty: {}", course.code, course.id, course.facultyId)
        return course.toResponse()
    }

    @GetMapping("/courses")
    fun listCourses(
        @RequestParam(required = false) search: String?,
        @RequestParam(required = false) branch: String?,
        @RequestParam(required = false) facultyId: UUID?,
        @RequestParam(required = false) semester: Int?,
        @RequestParam(required = false) section: String?,
        @RequestParam(required = false) academicSession: String?,
        @RequestParam(required = false) isActive: Boolean?,
        @RequestParam(defaultValue = "0") page: Int,
        @RequestParam(defaultValue = "50") size: Int
    ): Page<CourseResponse> {
        val pageable = PageRequest.of(page, size)
        val spec = Specification<Course> { root, _, cb ->
            val predicates = mutableListOf<Predicate>()
            branch?.trim()?.takeIf { it.isNotEmpty() }?.let { predicates += cb.equal(root.get<String>("branch"), it) }
            facultyId?.let { predicates += cb.equal(root.get<UUID>("facultyId"), it) }
            semester?.let { predicates += cb.equal(root.get<Int>("semester"), it) }
            section?.trim()?.takeIf { it.isNotEmpty() }?.let {
                predicates += cb.equal(cb.upper(root.get<String>("section")), it.uppercase())
            }
            academicSession?.trim()?.takeIf { it.isNotEmpty() }?.let { predicates += cb.equal(root.get<String>("academicSession"), it) }
            isActive?.let { predicates += cb.equal(root.get<Boolean>("isActive"), it) }
            search?.trim()?.takeIf { it.isNotEmpty() }?.let { term ->
                val pattern = "%${term.lowercase()}%"
                predicates += cb.or(
                    cb.like(cb.lower(root.get("code")), pattern),
                    cb.like(cb.lower(root.get("name")), pattern)
                )
            }
            cb.and(*predicates.toTypedArray())
        }
        return courseRepository.findAll(spec, pageable).map { it.toResponse() }
    }

    @PutMapping("/courses/{courseId}")
    fun updateCourse(
        @PathVariable courseId: UUID,
        @RequestBody request: UpdateCourseRequest
    ): CourseResponse {
        val course = courseRepository.findById(courseId)
            .orElseThrow { ResourceNotFoundException("Course", courseId.toString()) }

        if (request.code != null && request.code.trim().uppercase() != course.code) {
            val normalizedCode = request.code.trim().uppercase()
            if (courseRepository.existsByCode(normalizedCode)) {
                throw ResourceAlreadyExistsException("Course", normalizedCode)
            }
        }

        if (!request.clearFaculty && request.facultyId != null) {
            val faculty = userRepository.findById(request.facultyId).orElseThrow {
                ResourceNotFoundException("Faculty", request.facultyId.toString())
            }
            if (faculty.role != UserRole.FACULTY && faculty.role != UserRole.ADMIN) {
                throw com.secureattend.common.exception.ValidationException("facultyId", "Assigned user must have FACULTY role")
            }
        }

        val updatedFacultyId = when {
            request.clearFaculty -> null
            request.facultyId != null -> request.facultyId
            else -> course.facultyId
        }

        val updated = courseRepository.save(
            course.copy(
                code = request.code?.trim()?.uppercase() ?: course.code,
                name = request.name?.trim() ?: course.name,
                branch = if (request.branch != null) request.branch.trim() else course.branch,
                year = request.year ?: course.year,
                semester = request.semester ?: course.semester,
                section = if (request.section != null) {
                    request.section.trim().uppercase().takeIf { it.isNotEmpty() }
                } else {
                    course.section
                },
                facultyId = updatedFacultyId,
                academicSession = if (request.academicSession != null) request.academicSession.trim() else course.academicSession,
                courseType = if (request.courseType != null) request.courseType.trim().uppercase() else course.courseType,
                credits = request.credits ?: course.credits,
                isActive = request.isActive ?: course.isActive,
                updatedAt = Instant.now()
            )
        )

        log.info("Course updated: {}", courseId)
        return updated.toResponse()
    }

    @DeleteMapping("/courses/{courseId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Transactional
    fun deleteCourse(@PathVariable courseId: UUID) {
        if (!courseRepository.existsById(courseId)) {
            throw ResourceNotFoundException("Course", courseId.toString())
        }
        if (sessionRepository.existsByCourseId(courseId)) {
            throw com.secureattend.common.exception.ValidationException(
                "courseId",
                "Cannot delete course with existing lecture sessions. Deactivate the course instead to preserve attendance history."
            )
        }
        try {
            courseEnrollmentRepository.findByIdCourseId(courseId).forEach {
                courseEnrollmentRepository.delete(it)
            }
            courseEnrollmentRepository.flush()
            courseRepository.deleteById(courseId)
            courseRepository.flush()
            log.info("Course deleted: {}", courseId)
        } catch (e: Exception) {
            log.error("Failed to delete course $courseId", e)
            throw com.secureattend.common.exception.ValidationException(
                "courseId",
                "Cannot delete course due to associated records. Consider deactivating it instead."
            )
        }
    }

    // ---- Course Enrollment ----

    @PostMapping("/courses/{courseId}/enroll")
    fun enrollStudents(
        @PathVariable courseId: UUID,
        @RequestBody request: EnrollStudentsRequest
    ): EnrollStudentsResponse {
        val course = courseRepository.findById(courseId)
            .orElseThrow { ResourceNotFoundException("Course", courseId.toString()) }

        val courseBranch = course.branch?.trim()?.takeIf { it.isNotEmpty() }
            ?: throw com.secureattend.common.exception.ValidationException(
                "branch",
                "Cannot enroll students: Course '${course.code}' has no branch assigned."
            )
        val courseYear = course.year
            ?: throw com.secureattend.common.exception.ValidationException(
                "year",
                "Cannot enroll students: Course '${course.code}' has no year assigned."
            )
        val courseSemester = course.semester
            ?: throw com.secureattend.common.exception.ValidationException(
                "semester",
                "Cannot enroll students: Course '${course.code}' has no semester assigned."
            )
        val courseSection = course.section?.trim()?.takeIf { it.isNotEmpty() }
            ?: throw com.secureattend.common.exception.ValidationException(
                "section",
                "Cannot enroll students: Course '${course.code}' has no section assigned."
            )

        var enrolled = 0
        var alreadyEnrolled = 0

        request.studentIds.forEach { studentId ->
            val student = userRepository.findById(studentId).orElse(null) ?: return@forEach

            if (student.role != UserRole.STUDENT) {
                throw com.secureattend.common.exception.ValidationException(
                    "studentIds",
                    "User '${student.fullName}' is not a student and cannot be enrolled in course '${course.code}'."
                )
            }

            // Enforce that student matches the course's branch, year, semester, and section
            if (student.branch.isNullOrBlank() || !student.branch.equals(courseBranch, ignoreCase = true)) {
                throw com.secureattend.common.exception.ValidationException(
                    "branch",
                    "Student '${student.fullName}' (${student.branch ?: "No Branch"}) cannot be enrolled in course '${course.code}' ($courseBranch). Student and course must belong to the same branch."
                )
            }
            if (student.year != courseYear) {
                throw com.secureattend.common.exception.ValidationException(
                    "year",
                    "Student '${student.fullName}' (Year ${student.year ?: "Unset"}) cannot be enrolled in course '${course.code}' (Year $courseYear). Student and course must match the same year."
                )
            }
            if (student.semester != courseSemester) {
                throw com.secureattend.common.exception.ValidationException(
                    "semester",
                    "Student '${student.fullName}' (Sem ${student.semester ?: "Unset"}) cannot be enrolled in course '${course.code}' (Sem $courseSemester). Student and course must match the same semester."
                )
            }
            if (student.section.isNullOrBlank() || !student.section!!.trim().equals(courseSection, ignoreCase = true)) {
                throw com.secureattend.common.exception.ValidationException(
                    "section",
                    "Student '${student.fullName}' (Sec ${student.section ?: "Unset"}) cannot be enrolled in course '${course.code}' (Sec $courseSection). Student and course must match the same section."
                )
            }

            if (courseEnrollmentRepository.existsByIdStudentIdAndIdCourseId(studentId, courseId)) {
                alreadyEnrolled++
            } else {
                courseEnrollmentRepository.save(
                    CourseEnrollment(id = CourseEnrollmentId(studentId, courseId))
                )
                enrolled++
            }
        }

        log.info("Enrolled {} students into course {} ({} already enrolled)", enrolled, courseId, alreadyEnrolled)
        return EnrollStudentsResponse(enrolled = enrolled, alreadyEnrolled = alreadyEnrolled)
    }

    @DeleteMapping("/courses/{courseId}/enroll/{studentId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    fun unenrollStudent(@PathVariable courseId: UUID, @PathVariable studentId: UUID) {
        val id = CourseEnrollmentId(studentId, courseId)
        if (!courseEnrollmentRepository.existsById(id)) {
            throw ResourceNotFoundException("Enrollment", "$studentId in $courseId")
        }
        courseEnrollmentRepository.deleteById(id)
        log.info("Unenrolled student {} from course {}", studentId, courseId)
    }

    @GetMapping("/courses/{courseId}/students")
    fun listCourseStudents(@PathVariable courseId: UUID): List<EnrolledStudentResponse> {
        if (!courseRepository.existsById(courseId)) {
            throw ResourceNotFoundException("Course", courseId.toString())
        }

        val enrollments = courseEnrollmentRepository.findByIdCourseId(courseId)
        val studentIds = enrollments.map { it.id.studentId }.distinct()
        val studentsMap = userRepository.findAllById(studentIds)
            .filter { it.role == UserRole.STUDENT }
            .associateBy { it.id!! }

        return studentIds.mapNotNull { studentId ->
            val student = studentsMap[studentId] ?: return@mapNotNull null
            val enrollment = enrollments.firstOrNull { it.id.studentId == studentId } ?: return@mapNotNull null
            EnrolledStudentResponse(
                id = student.id!!,
                fullName = student.fullName,
                username = student.username,
                email = student.email,
                rollNo = student.rollNo,
                branch = student.branch,
                section = student.section,
                year = student.year,
                semester = student.semester,
                status = student.status,
                enrolledAt = enrollment.enrolledAt
            )
        }.sortedBy { it.fullName }
    }

    private fun findEligibleStudentsForCourse(course: Course): List<User> {
        val branch = course.branch?.trim()?.takeIf { it.isNotEmpty() } ?: return emptyList()
        val courseYear = course.year ?: return emptyList()
        val courseSemester = course.semester ?: return emptyList()
        val courseSection = course.section?.trim()?.takeIf { it.isNotEmpty() } ?: return emptyList()
        return userRepository.findByRoleAndStatus(UserRole.STUDENT, UserStatus.ACTIVE)
            .filter {
                it.branch.equals(branch, ignoreCase = true) &&
                    it.year == courseYear &&
                    it.semester == courseSemester &&
                    (it.section?.trim()?.equals(courseSection, ignoreCase = true) == true)
            }
    }

    @GetMapping("/courses/{courseId}/enroll-preview")
    fun getBulkEnrollPreview(@PathVariable courseId: UUID): BulkEnrollPreviewResponse {
        val course = courseRepository.findById(courseId)
            .orElseThrow { ResourceNotFoundException("Course", courseId.toString()) }

        val branch = course.branch?.trim()?.takeIf { it.isNotEmpty() }
        val courseYear = course.year
        val courseSemester = course.semester
        val courseSection = course.section?.trim()?.takeIf { it.isNotEmpty() }
        if (branch == null || courseYear == null || courseSemester == null || courseSection == null) {
            return BulkEnrollPreviewResponse(
                branch = branch,
                year = courseYear,
                semester = courseSemester,
                section = courseSection,
                totalBranchStudents = 0,
                alreadyEnrolledCount = 0,
                newToEnrollCount = 0
            )
        }

        val eligibleStudents = findEligibleStudentsForCourse(course)
        val enrollments = courseEnrollmentRepository.findByIdCourseId(courseId)
        val enrolledStudentIds = enrollments.map { it.id.studentId }.toSet()

        val alreadyEnrolled = eligibleStudents.count { enrolledStudentIds.contains(it.id!!) }
        val newToEnroll = eligibleStudents.count { !enrolledStudentIds.contains(it.id!!) }

        return BulkEnrollPreviewResponse(
            branch = branch,
            year = courseYear,
            semester = courseSemester,
            section = courseSection,
            totalBranchStudents = eligibleStudents.size,
            alreadyEnrolledCount = alreadyEnrolled,
            newToEnrollCount = newToEnroll
        )
    }

    @PostMapping("/courses/{courseId}/enroll-branch")
    fun bulkEnrollBranch(@PathVariable courseId: UUID): BulkEnrollResponse {
        val course = courseRepository.findById(courseId)
            .orElseThrow { ResourceNotFoundException("Course", courseId.toString()) }

        val branch = course.branch?.trim()?.takeIf { it.isNotEmpty() }
            ?: throw com.secureattend.common.exception.ValidationException(
                "branch",
                "Cannot bulk enroll: Course has no branch/department assigned."
            )
        val courseYear = course.year
            ?: throw com.secureattend.common.exception.ValidationException(
                "year",
                "Cannot bulk enroll: Course has no year assigned."
            )
        val courseSemester = course.semester
            ?: throw com.secureattend.common.exception.ValidationException(
                "semester",
                "Cannot bulk enroll: Course has no semester assigned."
            )
        val courseSection = course.section?.trim()?.takeIf { it.isNotEmpty() }
            ?: throw com.secureattend.common.exception.ValidationException(
                "section",
                "Cannot bulk enroll: Course has no section assigned."
            )

        val eligibleStudents = findEligibleStudentsForCourse(course)
        val enrollments = courseEnrollmentRepository.findByIdCourseId(courseId)
        val enrolledStudentIds = enrollments.map { it.id.studentId }.toSet()

        var enrolled = 0
        var alreadyEnrolled = 0

        eligibleStudents.forEach { student ->
            val studentId = student.id!!
            if (enrolledStudentIds.contains(studentId)) {
                alreadyEnrolled++
            } else {
                courseEnrollmentRepository.save(
                    CourseEnrollment(id = CourseEnrollmentId(studentId, courseId))
                )
                enrolled++
            }
        }

        log.info(
            "Bulk enrolled {} eligible students ({} / Yr {} / Sem {} / Sec {}) into course {} ({} already enrolled)",
            enrolled, branch, courseYear, courseSemester, courseSection, courseId, alreadyEnrolled
        )

        return BulkEnrollResponse(
            enrolledCount = enrolled,
            alreadyEnrolledCount = alreadyEnrolled,
            totalBranchStudents = eligibleStudents.size,
            branch = branch,
            year = courseYear,
            semester = courseSemester,
            section = courseSection
        )
    }

    // ---- User Management ----

    @GetMapping("/users")
    fun listUsers(
        @RequestParam(required = false) role: UserRole?,
        @RequestParam(required = false) search: String?,
        @RequestParam(required = false) status: UserStatus?,
        @RequestParam(required = false) branch: String?,
        @RequestParam(required = false) year: Int?,
        @RequestParam(required = false) semester: Int?,
        @RequestParam(defaultValue = "0") page: Int,
        @RequestParam(defaultValue = "100") size: Int
    ): Page<UserListItem> {
        val pageable = PageRequest.of(page, size)
        val spec = Specification<User> { root, _, cb ->
            val predicates = mutableListOf<Predicate>()
            role?.let { predicates += cb.equal(root.get<UserRole>("role"), it) }
            status?.let { predicates += cb.equal(root.get<UserStatus>("status"), it) }
            branch?.trim()?.takeIf { it.isNotEmpty() }?.let { predicates += cb.equal(root.get<String>("branch"), it) }
            year?.let { predicates += cb.equal(root.get<Int>("year"), it) }
            semester?.let { predicates += cb.equal(root.get<Int>("semester"), it) }
            search?.trim()?.takeIf { it.isNotEmpty() }?.let { term ->
                val pattern = "%${term.lowercase()}%"
                predicates += cb.or(
                    cb.like(cb.lower(root.get("fullName")), pattern),
                    cb.like(cb.lower(root.get("email")), pattern),
                    cb.like(cb.lower(cb.coalesce(root.get<String>("username"), "")), pattern),
                    cb.like(cb.lower(cb.coalesce(root.get<String>("rollNo"), "")), pattern),
                    cb.like(cb.lower(cb.coalesce(root.get<String>("employeeId"), "")), pattern)
                )
            }
            cb.and(*predicates.toTypedArray())
        }
        return userRepository.findAll(spec, pageable).map { it.toListItem() }
    }

    @GetMapping("/users/{userId}")
    fun getUser(@PathVariable userId: UUID): UserListItem {
        val user = userRepository.findById(userId)
            .orElseThrow { ResourceNotFoundException("User", userId.toString()) }
        return user.toListItem()
    }

    @PostMapping("/users")
    @ResponseStatus(HttpStatus.CREATED)
    fun createUser(@Valid @RequestBody request: CreateUserRequest): UserListItem {
        val normalizedEmail = request.email.trim().lowercase()
        val normalizedUsername = request.username?.trim()?.lowercase()

        // If student or faculty, enforce configured institutional email domains (when non-empty)
        val allowedDomains = props.auth.domainList()
        if (request.role in listOf(UserRole.STUDENT, UserRole.FACULTY) && allowedDomains.isNotEmpty()) {
            if (allowedDomains.none { normalizedEmail.endsWith(it) }) {
                throw com.secureattend.common.exception.ValidationException(
                    "email",
                    "Email must end with ${allowedDomains.joinToString(" or ")}"
                )
            }
        }

        if (userRepository.existsByEmail(normalizedEmail)) {
            throw ResourceAlreadyExistsException("User", normalizedEmail)
        }

        if (!normalizedUsername.isNullOrEmpty()) {
            if (!normalizedUsername.matches(Regex("^[a-zA-Z0-9_]{3,30}$"))) {
                throw com.secureattend.common.exception.ValidationException(
                    "username",
                    "Username must be 3-30 characters long and contain only letters, numbers, and underscores"
                )
            }
            if (userRepository.existsByUsername(normalizedUsername)) {
                throw ResourceAlreadyExistsException("Username", normalizedUsername)
            }
        }

        if (request.role == UserRole.STUDENT) {
            if (request.rollNo != null && !request.rollNo.trim().matches(Regex("^[0-9]+$"))) {
                throw com.secureattend.common.exception.ValidationException("rollNo", "Roll number must be numerical only")
            }
            if (request.year != null && request.year !in 1..4) {
                throw com.secureattend.common.exception.ValidationException("year", "Year must be between 1 and 4 for students")
            }
        }
        val normalizedEmployeeId = if (request.role == UserRole.FACULTY) {
            val empId = request.employeeId?.trim()
            if (empId.isNullOrBlank()) {
                throw com.secureattend.common.exception.ValidationException("employeeId", "Employee ID is required for faculty")
            }
            if (!employeeIdRegex.matches(empId)) {
                throw com.secureattend.common.exception.ValidationException(
                    "employeeId",
                    "Employee ID must be 2-50 characters using letters, numbers, -, _, ., or /"
                )
            }
            if (userRepository.existsByEmployeeIdIgnoreCase(empId)) {
                throw ResourceAlreadyExistsException("Employee ID", empId)
            }
            empId
        } else {
            null
        }

        // Admin-created users are immediately ACTIVE
        val user = userRepository.save(
            User(
                email = normalizedEmail,
                username = normalizedUsername,
                passwordHash = passwordEncoder.encode(request.password),
                fullName = request.fullName.trim(),
                role = request.role,
                status = UserStatus.ACTIVE,
                branch = if (request.role != UserRole.ADMIN) request.branch?.trim() else null,
                section = if (request.role == UserRole.STUDENT) request.section?.trim() else null,
                rollNo = if (request.role == UserRole.STUDENT) request.rollNo?.trim() else null,
                fatherName = if (request.role != UserRole.FACULTY) request.fatherName?.trim() else null,
                employeeId = normalizedEmployeeId,
                year = if (request.role == UserRole.STUDENT) request.year else null,
                semester = if (request.role == UserRole.STUDENT) request.semester else null
            )
        )

        log.info("Admin created new user: {} (username: {}) with role {}", user.email, user.username, user.role)
        return user.toListItem()
    }

    @PutMapping("/users/{userId}")
    fun updateUser(
        @PathVariable userId: UUID,
        @RequestBody request: UpdateUserRequest
    ): UserListItem {
        val user = userRepository.findById(userId)
            .orElseThrow { ResourceNotFoundException("User", userId.toString()) }

        val newEmail = request.email?.trim()?.lowercase()
        val allowedDomains = props.auth.domainList()
        if (newEmail != null && newEmail != user.email) {
            if (user.role in listOf(UserRole.STUDENT, UserRole.FACULTY) &&
                allowedDomains.isNotEmpty() &&
                allowedDomains.none { newEmail.endsWith(it) }
            ) {
                throw com.secureattend.common.exception.ValidationException(
                    "email",
                    "Email must end with ${allowedDomains.joinToString(" or ")}"
                )
            }
            if (userRepository.existsByEmail(newEmail)) {
                throw ResourceAlreadyExistsException("User", newEmail)
            }
        }

        val newUsername = request.username?.trim()?.lowercase()
        if (newUsername != null && newUsername != user.username) {
            if (!newUsername.matches(Regex("^[a-zA-Z0-9_]{3,30}$"))) {
                throw com.secureattend.common.exception.ValidationException(
                    "username",
                    "Username must be 3-30 characters long and contain only letters, numbers, and underscores"
                )
            }
            if (userRepository.existsByUsername(newUsername)) {
                throw ResourceAlreadyExistsException("Username", newUsername)
            }
        }

        val effectiveRole = request.role ?: user.role
        if (effectiveRole == UserRole.STUDENT && request.rollNo != null) {
            if (!request.rollNo.trim().matches(Regex("^[0-9]+$"))) {
                throw com.secureattend.common.exception.ValidationException("rollNo", "Roll number must be numerical only")
            }
        }
        if (effectiveRole == UserRole.STUDENT && request.year != null && request.year !in 1..4) {
            throw com.secureattend.common.exception.ValidationException("year", "Year must be between 1 and 4 for students")
        }
        val nextEmployeeId: String? = when (effectiveRole) {
            UserRole.FACULTY -> {
                if (request.employeeId != null) {
                    val empId = request.employeeId.trim()
                    if (empId.isEmpty()) {
                        throw com.secureattend.common.exception.ValidationException("employeeId", "Employee ID cannot be blank")
                    }
                    if (!employeeIdRegex.matches(empId)) {
                        throw com.secureattend.common.exception.ValidationException(
                            "employeeId",
                            "Employee ID must be 2-50 characters using letters, numbers, -, _, ., or /"
                        )
                    }
                    val owner = userRepository.findByEmployeeIdIgnoreCase(empId)
                    if (owner != null && owner.id != user.id) {
                        throw ResourceAlreadyExistsException("Employee ID", empId)
                    }
                    empId
                } else {
                    user.employeeId
                }
            }
            else -> null
        }

        val updated = userRepository.save(
            user.copy(
                email = newEmail ?: user.email,
                username = newUsername ?: user.username,
                fullName = request.fullName?.trim() ?: user.fullName,
                role = effectiveRole,
                branch = if (effectiveRole != UserRole.ADMIN) {
                    if (request.branch != null) request.branch.trim() else user.branch
                } else {
                    null
                },
                section = if (effectiveRole == UserRole.STUDENT) {
                    if (request.section != null) request.section.trim() else user.section
                } else {
                    null
                },
                rollNo = if (effectiveRole == UserRole.STUDENT) {
                    if (request.rollNo != null) request.rollNo.trim() else user.rollNo
                } else {
                    null
                },
                fatherName = if (effectiveRole != UserRole.FACULTY) {
                    if (request.fatherName != null) request.fatherName.trim() else user.fatherName
                } else {
                    null
                },
                employeeId = nextEmployeeId,
                year = if (effectiveRole == UserRole.STUDENT) (request.year ?: user.year) else null,
                semester = if (effectiveRole == UserRole.STUDENT) (request.semester ?: user.semester) else null,
                updatedAt = Instant.now()
            )
        )

        log.info("Admin updated user profile: {}", userId)
        return updated.toListItem()
    }

    @PatchMapping("/users/{userId}/status")
    fun updateUserStatus(
        @PathVariable userId: UUID,
        @RequestBody request: UpdateUserStatusRequest
    ): UserListItem {
        val currentAdminId = currentUserId()
        if (userId == currentAdminId && request.status != UserStatus.ACTIVE) {
            throw com.secureattend.common.exception.ValidationException("status", "Cannot deactivate your own admin account")
        }

        val user = userRepository.findById(userId)
            .orElseThrow { ResourceNotFoundException("User", userId.toString()) }

        val updated = userRepository.save(
            user.copy(status = request.status, updatedAt = Instant.now())
        )
        log.info("Admin updated status for user {} to {}", user.email, request.status)
        return updated.toListItem()
    }

    @DeleteMapping("/users/{userId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Transactional
    fun deleteUser(@PathVariable userId: UUID) {
        val currentAdminId = currentUserId()
        if (userId == currentAdminId) {
            throw com.secureattend.common.exception.ValidationException("userId", "Cannot delete your own admin account")
        }

        val user = userRepository.findById(userId)
            .orElseThrow { ResourceNotFoundException("User", userId.toString()) }

        // Fail cleanly before removing child rows when non-nullable ownership records exist
        if (sessionRepository.existsByFacultyId(userId)) {
            throw com.secureattend.common.exception.ValidationException(
                "userId",
                "Cannot delete user who owns lecture sessions. Consider deactivating the account instead."
            )
        }
        if (courseRepository.existsByCreatedBy(userId)) {
            throw com.secureattend.common.exception.ValidationException(
                "userId",
                "Cannot delete user who created courses. Consider deactivating the account instead."
            )
        }

        try {
            // Remove all device registrations for user
            deviceRegistrationRepository.findAllByStudentId(userId).forEach {
                deviceRegistrationRepository.delete(it)
            }
            // Remove face embeddings and stored photos
            faceEmbeddingRepository.findByStudentId(userId)?.let {
                faceEmbeddingRepository.delete(it)
            }
            facePhotoRepository.deleteByPhotoTypeAndReferenceId(FacePhotoType.ENROLLED, userId)
            facePhotoRepository.deleteByPhotoTypeAndReferenceId(FacePhotoType.PROFILE, userId)
            profileChangeRequestRepository.findByUserIdOrderByCreatedAtDesc(userId).forEach { req ->
                req.id?.let { reqId ->
                    facePhotoRepository.deleteByPhotoTypeAndReferenceId(FacePhotoType.PROFILE_PENDING, reqId)
                }
                profileChangeRequestRepository.delete(req)
            }
            passwordResetTokenRepository.deleteByUserId(userId)
            // Preserve review history for other students if this user acted as reviewer
            reviewQueueRepository.findByReviewedBy(userId).forEach { entry ->
                entry.reviewedBy = null
                reviewQueueRepository.save(entry)
            }
            // Remove anomaly features, scan artifacts, and scan history referencing this user
            anomalyScanFeatureRepository.deleteByStudentId(userId)
            val userScans = scanRepository.findByStudentId(userId)
            userScans.forEach { scan ->
                val scanId = scan.id ?: return@forEach
                facePhotoRepository.deleteByPhotoTypeAndReferenceId(FacePhotoType.SCAN, scanId)
                reviewQueueRepository.findByScanId(scanId)?.let { reviewQueueRepository.delete(it) }
                scanLayerResultRepository.findByScanId(scanId).forEach { scanLayerResultRepository.delete(it) }
            }
            scanRepository.flush()
            if (userScans.isNotEmpty()) {
                scanRepository.deleteAll(userScans)
                scanRepository.flush()
            }
            // Remove course enrollments
            courseEnrollmentRepository.findByIdStudentId(userId).forEach {
                courseEnrollmentRepository.delete(it)
            }
            // Unassign any courses where this user is listed as faculty
            val assignedCourses = courseRepository.findAll().filter { it.facultyId == userId }
            assignedCourses.forEach { course ->
                courseRepository.save(course.copy(facultyId = null, updatedAt = Instant.now()))
            }
            userRepository.flush()
            userRepository.deleteById(userId)
            userRepository.flush()
            log.info("Admin permanently deleted user: {} ({})", user.email, userId)
        } catch (e: Exception) {
            log.error("Failed to delete user $userId", e)
            throw com.secureattend.common.exception.ValidationException(
                "userId",
                "Cannot delete user due to associated records. Consider deactivating the account instead."
            )
        }
    }

    // ---- User Approval ----

    @PatchMapping("/users/{userId}/approve")
    fun approveUser(@PathVariable userId: UUID): UserListItem {
        val user = userRepository.findById(userId)
            .orElseThrow { ResourceNotFoundException("User", userId.toString()) }
        val previousStatus = user.status
        val updated = userRepository.save(
            user.copy(status = UserStatus.ACTIVE, updatedAt = Instant.now())
        )
        log.info("Admin approved user: {} ({})", updated.email, updated.id)
        if (previousStatus == UserStatus.PENDING &&
            (updated.role == UserRole.STUDENT || updated.role == UserRole.FACULTY)
        ) {
            emailService.sendAccountApprovedEmail(updated)
        }
        return updated.toListItem()
    }

    @DeleteMapping("/users/{userId}/reject")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Transactional
    fun rejectUser(@PathVariable userId: UUID) {
        if (!userRepository.existsById(userId)) {
            throw ResourceNotFoundException("User", userId.toString())
        }
        courseEnrollmentRepository.findByIdStudentId(userId).forEach {
            courseEnrollmentRepository.delete(it)
        }
        userRepository.deleteById(userId)
        log.info("Admin rejected and deleted user: {}", userId)
    }

    @DeleteMapping("/users/{userId}/device")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    fun resetUserDevice(@PathVariable userId: UUID) {
        if (!userRepository.existsById(userId)) {
            throw ResourceNotFoundException("User", userId.toString())
        }
        val activeDevice = deviceRegistrationRepository.findByStudentIdAndIsActiveTrue(userId)
            ?: throw ResourceNotFoundException("Active device registration", userId.toString())
        activeDevice.isActive = false
        activeDevice.deactivatedAt = Instant.now()
        deviceRegistrationRepository.save(activeDevice)
        log.info("Admin deactivated active device {} for user {}", activeDevice.id, userId)
    }

    @DeleteMapping("/users/{userId}/face")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Transactional
    fun resetUserFace(@PathVariable userId: UUID) {
        if (!userRepository.existsById(userId)) {
            throw ResourceNotFoundException("User", userId.toString())
        }
        val existingEmbedding = faceEmbeddingRepository.findByStudentId(userId)
        val existingPhoto = facePhotoRepository.findByPhotoTypeAndReferenceId(FacePhotoType.ENROLLED, userId)
        if (existingEmbedding == null && existingPhoto == null) {
            throw ResourceNotFoundException("Face embedding", userId.toString())
        }
        existingEmbedding?.let { faceEmbeddingRepository.delete(it) }
        facePhotoRepository.deleteByPhotoTypeAndReferenceId(FacePhotoType.ENROLLED, userId)
        faceEmbeddingRepository.flush()
        log.info("Admin removed face embedding and enrolled photo for user {}", userId)
    }

    @PatchMapping("/users/{userId}/password")
    fun resetUserPassword(
        @PathVariable userId: UUID,
        @Valid @RequestBody request: ResetPasswordRequest
    ): Map<String, String> {
        val user = userRepository.findById(userId)
            .orElseThrow { ResourceNotFoundException("User", userId.toString()) }
        user.passwordHash = passwordEncoder.encode(request.newPassword)
        user.updatedAt = Instant.now()
        userRepository.save(user)
        log.info("Admin reset password for user {} ({})", user.email, userId)
        return mapOf("message" to "Password updated successfully")
    }

    // ---- Excel Bulk Onboarding & Sample Templates ----

    @GetMapping("/users/import-template")
    fun downloadImportTemplate(@RequestParam(defaultValue = "STUDENT") role: UserRole): ResponseEntity<ByteArray> {
        if (role == UserRole.ADMIN) {
            throw com.secureattend.common.exception.ValidationException("role", "Sample template is supported for STUDENT and FACULTY only")
        }
        val bytes = excelImportExportService.generateImportTemplate(role)
        val filename = if (role == UserRole.STUDENT) "student_import_template.xlsx" else "faculty_import_template.xlsx"
        return xlsxResponse(bytes, filename)
    }

    @PostMapping("/users/import", consumes = [MediaType.MULTIPART_FORM_DATA_VALUE])
    fun importUsersFromExcel(
        @RequestParam("file") file: MultipartFile,
        @RequestParam(defaultValue = "STUDENT") role: UserRole,
        @RequestParam(required = false) defaultPassword: String?
    ): BulkImportResult {
        if (file.isEmpty) {
            throw com.secureattend.common.exception.ValidationException("file", "Please select a valid .xlsx or .csv file")
        }
        val result = excelImportExportService.importUsers(
            bytes = file.bytes,
            filename = file.originalFilename ?: "upload.xlsx",
            role = role,
            defaultPassword = defaultPassword
        )
        log.info("Admin Excel import (role={}): {} created, {} skipped out of {} rows",
            role, result.createdCount, result.skippedCount, result.totalRows)
        return result
    }

    // ---- Institutional Analytics, Matrix & Shortage Reports ----

    @GetMapping("/stats")
    fun getDashboardStats(): AdminDashboardStats {
        val zone = ZoneId.of(props.anomaly.timezone)
        val today = LocalDate.now(zone)
        val sevenDaysAgo = today.minusDays(6).atStartOfDay(zone).toInstant()
        val recentScans = scanRepository.findBySubmittedAtAfter(sevenDaysAgo)

        val scansByDate = recentScans.groupBy { it.submittedAt.atZone(zone).toLocalDate() }
        val trend = (0L..6L).map { offset ->
            val d = today.minusDays(6 - offset)
            val dayScans = scansByDate[d].orEmpty()
            DailyAttendancePoint(
                date = d.toString(),
                present = dayScans.count { it.finalStatus == ScanStatus.PRESENT }.toLong(),
                flagged = dayScans.count { it.finalStatus == ScanStatus.FLAGGED }.toLong(),
                rejected = dayScans.count { it.finalStatus == ScanStatus.REJECTED }.toLong()
            )
        }

        return AdminDashboardStats(
            totalCourses = courseRepository.count(),
            activeCourses = courseRepository.countByIsActiveTrue(),
            totalStudents = userRepository.countByRole(UserRole.STUDENT),
            totalFaculty = userRepository.countByRole(UserRole.FACULTY),
            totalAdmins = userRepository.countByRole(UserRole.ADMIN),
            pendingApprovals = userRepository.countByStatus(UserStatus.PENDING),
            activeSessions = sessionRepository.countByStatus(SessionStatus.ACTIVE),
            totalSessions = sessionRepository.count(),
            pendingReviews = reviewQueueRepository.countByReviewDecisionIsNull(),
            weeklyTrend = trend
        )
    }

    @GetMapping("/courses/{courseId}/attendance-matrix")
    fun getCourseAttendanceMatrix(@PathVariable courseId: UUID): CourseAttendanceMatrixResponse {
        val course = courseRepository.findById(courseId)
            .orElseThrow { ResourceNotFoundException("Course", courseId.toString()) }
        if (!isCurrentAdmin() && course.facultyId != currentUserId()) {
            throw ForbiddenException("You can only view the attendance matrix for your assigned courses")
        }
        return buildCourseMatrix(course)
    }

    @GetMapping("/courses/{courseId}/attendance-export")
    fun exportCourseAttendance(@PathVariable courseId: UUID): ResponseEntity<ByteArray> {
        val course = courseRepository.findById(courseId)
            .orElseThrow { ResourceNotFoundException("Course", courseId.toString()) }
        if (!isCurrentAdmin() && course.facultyId != currentUserId()) {
            throw ForbiddenException("You can only export attendance for your assigned courses")
        }
        val matrix = buildCourseMatrix(course)
        val bytes = excelImportExportService.generateCourseAttendanceWorkbook(course, matrix)
        return xlsxResponse(bytes, "attendance_${course.code}.xlsx")
    }

    @GetMapping("/reports/shortages")
    fun getShortagesReport(
        @RequestParam(defaultValue = "75.0") threshold: Double,
        @RequestParam(required = false) branch: String?
    ): List<ShortageReportItem> {
        return computeShortages(threshold, branch)
    }

    @GetMapping("/reports/shortages/export")
    fun exportShortagesReport(
        @RequestParam(defaultValue = "75.0") threshold: Double,
        @RequestParam(required = false) branch: String?
    ): ResponseEntity<ByteArray> {
        val shortages = computeShortages(threshold, branch)
        val bytes = excelImportExportService.generateShortagesWorkbook(shortages, threshold)
        return xlsxResponse(bytes, "attendance_shortages_below_${threshold.toInt()}pct.xlsx")
    }

    private fun buildCourseMatrix(course: Course): CourseAttendanceMatrixResponse {
        val courseId = course.id!!
        val sessions = sessionRepository.findByCourseIdOrderByStartedAtAsc(courseId)
        val sessionIds = sessions.mapNotNull { it.id }
        val scans = if (sessionIds.isEmpty()) emptyList() else scanRepository.findBySessionIdIn(sessionIds)
        val scanMap = scans.groupBy { it.studentId to it.sessionId }

        val enrollments = courseEnrollmentRepository.findByIdCourseId(courseId)
        val enrolledAtByStudent = enrollments.associate { it.id.studentId to it.enrolledAt }
        val studentIds = enrollments.map { it.id.studentId }.distinct()
        val students = userRepository.findAllById(studentIds)
            .filter { it.role == UserRole.STUDENT }
            .sortedWith(compareBy({ it.rollNo ?: "" }, { it.fullName }))

        val rows = students.map { st ->
            val stId = st.id!!
            val enrolledAt = enrolledAtByStudent[stId]
            var attended = 0
            var total = 0
            val marks = sessions.map { sess ->
                val list = scanMap[stId to sess.id].orEmpty()
                val isEligible = (enrolledAt == null || !sess.startedAt.isBefore(enrolledAt)) || list.isNotEmpty()
                if (!isEligible) {
                    "—"
                } else {
                    total++
                    when {
                        list.any { it.finalStatus == ScanStatus.PRESENT } -> {
                            attended++
                            "P"
                        }
                        list.any { it.finalStatus == ScanStatus.FLAGGED } -> "F"
                        list.any { it.finalStatus == ScanStatus.REJECTED } -> "R"
                        else -> "A"
                    }
                }
            }
            val pct = if (total == 0) 100.0 else ((attended * 1000.0 / total).roundToInt() / 10.0)
            MatrixStudentRow(
                studentId = stId,
                fullName = st.fullName,
                email = st.email,
                rollNo = st.rollNo,
                branch = st.branch,
                section = st.section,
                marks = marks,
                attendedCount = attended,
                totalSessions = total,
                attendancePercentage = pct
            )
        }

        return CourseAttendanceMatrixResponse(
            courseId = courseId,
            courseCode = course.code,
            courseName = course.name,
            branch = course.branch,
            sessions = sessions.map { MatrixSessionColumn(it.id!!, it.startedAt, it.status) },
            students = rows
        )
    }

    private fun computeShortages(threshold: Double, branchFilter: String?): List<ShortageReportItem> {
        val normalizedBranch = branchFilter?.trim()?.takeIf { it.isNotEmpty() }
        val courses = courseRepository.findAll().filter {
            it.isActive && (normalizedBranch == null || it.branch.equals(normalizedBranch, ignoreCase = true))
        }
        val items = mutableListOf<ShortageReportItem>()
        for (course in courses) {
            val matrix = buildCourseMatrix(course)
            if (matrix.sessions.isEmpty()) continue
            for (row in matrix.students) {
                if (row.totalSessions == 0) continue
                if (row.attendancePercentage < threshold) {
                    items += ShortageReportItem(
                        studentId = row.studentId,
                        studentName = row.fullName,
                        studentEmail = row.email,
                        rollNo = row.rollNo,
                        branch = row.branch,
                        courseId = matrix.courseId,
                        courseCode = matrix.courseCode,
                        courseName = matrix.courseName,
                        attendedCount = row.attendedCount,
                        totalSessions = row.totalSessions,
                        attendancePercentage = row.attendancePercentage
                    )
                }
            }
        }
        return items.sortedWith(compareBy({ it.attendancePercentage }, { it.rollNo ?: "" }))
    }

    private fun xlsxResponse(bytes: ByteArray, filename: String): ResponseEntity<ByteArray> {
        val headers = HttpHeaders().apply {
            contentType = MediaType.parseMediaType("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")
            contentDisposition = ContentDisposition.attachment().filename(filename).build()
        }
        return ResponseEntity(bytes, headers, HttpStatus.OK)
    }

    private fun Course.toResponse(): CourseResponse {
        val faculty = facultyId?.let { userRepository.findById(it).orElse(null) }
        val enrolledCount = id?.let { courseEnrollmentRepository.countEnrolledStudentsByCourseId(it) } ?: 0L
        return CourseResponse(
            id = id!!,
            code = code,
            name = name,
            branch = branch,
            year = year,
            semester = semester,
            section = section,
            facultyId = facultyId,
            facultyName = faculty?.fullName,
            facultyEmail = faculty?.email,
            academicSession = academicSession,
            courseType = courseType,
            credits = credits,
            isActive = isActive,
            enrolledCount = enrolledCount,
            createdAt = createdAt
        )
    }

    private fun User.toListItem(): UserListItem {
        val faceEnrolled = if (role == UserRole.STUDENT && id != null) faceEmbeddingRepository.existsByStudentId(id) else null
        val deviceRegistered = if (role == UserRole.STUDENT && id != null) deviceRegistrationRepository.existsByStudentIdAndIsActiveTrue(id) else null

        return UserListItem(
            id = id!!,
            email = email,
            username = username,
            fullName = fullName,
            role = role,
            status = status,
            branch = branch,
            section = section,
            rollNo = rollNo,
            fatherName = fatherName,
            employeeId = employeeId,
            year = year,
            semester = semester,
            createdAt = createdAt,
            faceEnrolled = faceEnrolled,
            deviceRegistered = deviceRegistered,
            profilePhotoVersion = profilePhotoUpdatedAt?.toEpochMilli()
        )
    }
}
