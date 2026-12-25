package com.secureattend.faculty

import com.fasterxml.jackson.core.type.TypeReference
import com.fasterxml.jackson.databind.ObjectMapper
import com.secureattend.common.entity.Course
import com.secureattend.common.entity.DeviceRegistration
import com.secureattend.common.entity.FacePhotoType
import com.secureattend.common.entity.ScanStatus
import com.secureattend.common.entity.User
import com.secureattend.common.entity.UserRole
import com.secureattend.common.entity.UserStatus
import com.secureattend.common.exception.ForbiddenException
import com.secureattend.common.exception.ResourceNotFoundException
import com.secureattend.common.repository.CourseEnrollmentRepository
import com.secureattend.common.repository.CourseRepository
import com.secureattend.common.repository.DeviceRegistrationRepository
import com.secureattend.common.repository.FaceEmbeddingRepository
import com.secureattend.common.repository.FacePhotoRepository
import com.secureattend.common.repository.ScanRepository
import com.secureattend.common.repository.SessionRepository
import com.secureattend.common.repository.UserRepository
import org.slf4j.LoggerFactory
import org.springframework.security.core.context.SecurityContextHolder
import org.springframework.transaction.annotation.Transactional
import org.springframework.web.bind.annotation.*
import java.time.Instant
import java.util.UUID
import kotlin.math.roundToInt

// ---- DTOs ----

data class FacultyDeviceInfo(
    val id: UUID,
    val studentId: UUID,
    val maskedFingerprint: String,
    val deviceLabel: String,
    val platform: String?,
    val deviceInfo: Map<String, String>,
    val isActive: Boolean,
    val registeredAt: Instant,
    val deactivatedAt: Instant? = null
)

data class FacultyStudentCourseItem(
    val courseId: UUID,
    val courseCode: String,
    val courseName: String,
    val branch: String? = null,
    val year: Int? = null,
    val semester: Int? = null,
    val academicSession: String? = null,
    val courseType: String? = null,
    val credits: Int? = null,
    val facultyName: String? = null,
    val enrolledAt: Instant,
    val attendedSessions: Int,
    val flaggedSessions: Int,
    val totalSessions: Int,
    val attendancePercentage: Double
)

data class FacultyStudentSummary(
    val id: UUID,
    val rollNo: String? = null,
    val fullName: String,
    val username: String? = null,
    val email: String,
    val fatherName: String? = null,
    val branch: String? = null,
    val section: String? = null,
    val year: Int? = null,
    val semester: Int? = null,
    val status: UserStatus,
    val faceEnrolled: Boolean,
    val deviceRegistered: Boolean,
    val profilePhotoVersion: Long? = null,
    val activeDevice: FacultyDeviceInfo? = null,
    val deviceHistoryCount: Int,
    val assignedCourses: List<FacultyStudentCourseItem>
)

data class FacultyStudentDetailResponse(
    val id: UUID,
    val rollNo: String? = null,
    val fullName: String,
    val username: String? = null,
    val email: String,
    val fatherName: String? = null,
    val branch: String? = null,
    val section: String? = null,
    val year: Int? = null,
    val semester: Int? = null,
    val status: UserStatus,
    val createdAt: Instant,
    val faceEnrolled: Boolean,
    val deviceRegistered: Boolean,
    val profilePhotoVersion: Long? = null,
    val assignedCourses: List<FacultyStudentCourseItem>,
    val devices: List<FacultyDeviceInfo>
)

// ---- Controller ----

@RestController
@RequestMapping("/api/faculty")
class FacultyController(
    private val courseRepository: CourseRepository,
    private val courseEnrollmentRepository: CourseEnrollmentRepository,
    private val userRepository: UserRepository,
    private val deviceRegistrationRepository: DeviceRegistrationRepository,
    private val faceEmbeddingRepository: FaceEmbeddingRepository,
    private val facePhotoRepository: FacePhotoRepository,
    private val sessionRepository: SessionRepository,
    private val scanRepository: ScanRepository
) {
    private val log = LoggerFactory.getLogger(javaClass)
    private val objectMapper = ObjectMapper()

    private fun currentUserId(): UUID =
        UUID.fromString(SecurityContextHolder.getContext().authentication.principal as String)

    private fun isCurrentAdmin(): Boolean =
        SecurityContextHolder.getContext().authentication.authorities.any { it.authority == "ROLE_ADMIN" }

    private fun resolveScopedCourses(courseId: UUID?): List<Course> {
        val requesterId = currentUserId()
        val isAdmin = isCurrentAdmin()

        val baseCourses = if (isAdmin) {
            courseRepository.findAll().filter { it.isActive }
        } else {
            courseRepository.findByFacultyIdAndIsActiveTrue(requesterId)
        }

        if (courseId == null) return baseCourses

        val selected = courseRepository.findById(courseId)
            .orElseThrow { ResourceNotFoundException("Course", courseId.toString()) }
        if (!isAdmin && selected.facultyId != requesterId) {
            throw ForbiddenException("You are not assigned as instructor for course ${selected.code}")
        }
        return listOf(selected)
    }

    private fun ensureStudentAccess(studentId: UUID, scopedCourses: List<Course>): List<Course> {
        val enrollments = courseEnrollmentRepository.findByIdStudentId(studentId)
        val enrolledCourseIds = enrollments.map { it.id.courseId }.toSet()
        val sharedCourses = scopedCourses.filter { it.id in enrolledCourseIds }

        if (!isCurrentAdmin() && sharedCourses.isEmpty()) {
            throw ForbiddenException("Student is not enrolled in any of your assigned active courses")
        }
        return sharedCourses
    }

    @GetMapping("/students")
    fun listAssignedStudents(
        @RequestParam(required = false) courseId: UUID?
    ): List<FacultyStudentSummary> {
        val scopedCourses = resolveScopedCourses(courseId)
        if (scopedCourses.isEmpty()) return emptyList()

        val courseMap = scopedCourses.associateBy { it.id!! }
        val courseIds = courseMap.keys.toList()

        val enrollments = courseEnrollmentRepository.findByIdCourseIdIn(courseIds)
        if (enrollments.isEmpty()) return emptyList()

        val enrollmentsByStudent = enrollments.groupBy { it.id.studentId }
        val studentMap = userRepository.findAllById(enrollmentsByStudent.keys)
            .filter { it.role == UserRole.STUDENT }
            .associateBy { it.id!! }

        val facultyNames = scopedCourses.mapNotNull { it.facultyId }.distinct()
            .let { userRepository.findAllById(it).associate { u -> u.id!! to u.fullName } }

        val sessionsByCourse = sessionRepository.findByCourseIdIn(courseIds).groupBy { it.courseId }
        val allSessionIds = sessionsByCourse.values.flatten().mapNotNull { it.id }
        val scansBySession = if (allSessionIds.isEmpty()) {
            emptyMap()
        } else {
            scanRepository.findBySessionIdIn(allSessionIds).groupBy { it.sessionId }
        }

        return enrollmentsByStudent.entries.mapNotNull { (studentId, studentEnrollments) ->
            val student = studentMap[studentId] ?: return@mapNotNull null
            buildStudentSummary(
                student = student,
                studentEnrollments = studentEnrollments,
                courseMap = courseMap,
                facultyNames = facultyNames,
                sessionsByCourse = sessionsByCourse,
                scansBySession = scansBySession
            )
        }.sortedWith(
            compareBy<FacultyStudentSummary>(
                { it.rollNo.isNullOrBlank() },
                { it.rollNo ?: "" },
                { it.fullName.lowercase() }
            )
        )
    }

    @GetMapping("/students/{studentId}")
    fun getAssignedStudentDetail(
        @PathVariable studentId: UUID
    ): FacultyStudentDetailResponse {
        val student = userRepository.findById(studentId)
            .orElseThrow { ResourceNotFoundException("Student", studentId.toString()) }
        if (student.role != UserRole.STUDENT) {
            throw ResourceNotFoundException("Student", studentId.toString())
        }

        val scopedCourses = resolveScopedCourses(null)
        val accessibleCourses = ensureStudentAccess(studentId, scopedCourses)
        val targetCourseMap = if (isCurrentAdmin() && accessibleCourses.isEmpty()) {
            courseEnrollmentRepository.findByIdStudentId(studentId)
                .mapNotNull { courseRepository.findById(it.id.courseId).orElse(null) }
                .associateBy { it.id!! }
        } else {
            accessibleCourses.associateBy { it.id!! }
        }

        val targetCourseIds = targetCourseMap.keys.toList()
        val enrollments = courseEnrollmentRepository.findByIdStudentId(studentId)
            .filter { it.id.courseId in targetCourseMap.keys }

        val facultyNames = targetCourseMap.values.mapNotNull { it.facultyId }.distinct()
            .let { userRepository.findAllById(it).associate { u -> u.id!! to u.fullName } }

        val sessionsByCourse = if (targetCourseIds.isEmpty()) {
            emptyMap()
        } else {
            sessionRepository.findByCourseIdIn(targetCourseIds).groupBy { it.courseId }
        }
        val allSessionIds = sessionsByCourse.values.flatten().mapNotNull { it.id }
        val scansBySession = if (allSessionIds.isEmpty()) {
            emptyMap()
        } else {
            scanRepository.findBySessionIdIn(allSessionIds).groupBy { it.sessionId }
        }

        val courseItems = buildCourseItems(
            studentId = studentId,
            studentEnrollments = enrollments,
            courseMap = targetCourseMap,
            facultyNames = facultyNames,
            sessionsByCourse = sessionsByCourse,
            scansBySession = scansBySession
        )

        val devices = deviceRegistrationRepository.findAllByStudentId(studentId)
            .sortedByDescending { it.registeredAt }
            .map { it.toDeviceInfo() }

        val faceEnrolled = faceEmbeddingRepository.existsByStudentId(studentId)

        return FacultyStudentDetailResponse(
            id = student.id!!,
            rollNo = student.rollNo,
            fullName = student.fullName,
            username = student.username,
            email = student.email,
            fatherName = student.fatherName,
            branch = student.branch,
            section = student.section,
            year = student.year,
            semester = student.semester,
            status = student.status,
            createdAt = student.createdAt,
            faceEnrolled = faceEnrolled,
            deviceRegistered = devices.any { it.isActive },
            profilePhotoVersion = student.profilePhotoUpdatedAt?.toEpochMilli(),
            assignedCourses = courseItems,
            devices = devices
        )
    }

    @DeleteMapping("/students/{studentId}/device")
    fun unbindAssignedStudentDevice(
        @PathVariable studentId: UUID,
        @RequestParam(required = false) deviceId: UUID?
    ): Map<String, Any> {
        if (!userRepository.existsById(studentId)) {
            throw ResourceNotFoundException("Student", studentId.toString())
        }

        val scopedCourses = resolveScopedCourses(null)
        ensureStudentAccess(studentId, scopedCourses)

        val targetDevice = if (deviceId != null) {
            deviceRegistrationRepository.findById(deviceId)
                .orElseThrow { ResourceNotFoundException("Device registration", deviceId.toString()) }
                .also {
                    if (it.studentId != studentId) {
                        throw ForbiddenException("Device does not belong to student $studentId")
                    }
                    if (!it.isActive) {
                        throw ResourceNotFoundException("Active device registration", deviceId.toString())
                    }
                }
        } else {
            deviceRegistrationRepository.findByStudentIdAndIsActiveTrue(studentId)
                ?: throw ResourceNotFoundException("Active device registration", studentId.toString())
        }

        targetDevice.isActive = false
        targetDevice.deactivatedAt = Instant.now()
        deviceRegistrationRepository.save(targetDevice)

        log.info(
            "Instructor {} removed device binding {} for student {}",
            currentUserId(),
            targetDevice.id,
            studentId
        )

        return mapOf(
            "message" to "Bound device removed successfully",
            "studentId" to studentId,
            "deviceId" to targetDevice.id!!
        )
    }

    @DeleteMapping("/students/{studentId}/face")
    @Transactional
    fun removeAssignedStudentFace(@PathVariable studentId: UUID): Map<String, Any> {
        if (!userRepository.existsById(studentId)) {
            throw ResourceNotFoundException("Student", studentId.toString())
        }

        val scopedCourses = resolveScopedCourses(null)
        ensureStudentAccess(studentId, scopedCourses)

        val existingEmbedding = faceEmbeddingRepository.findByStudentId(studentId)
        val existingPhoto = facePhotoRepository.findByPhotoTypeAndReferenceId(FacePhotoType.ENROLLED, studentId)
        if (existingEmbedding == null && existingPhoto == null) {
            throw ResourceNotFoundException("Face embedding", studentId.toString())
        }

        existingEmbedding?.let { faceEmbeddingRepository.delete(it) }
        facePhotoRepository.deleteByPhotoTypeAndReferenceId(FacePhotoType.ENROLLED, studentId)
        faceEmbeddingRepository.flush()

        log.info(
            "Instructor {} removed face embedding and enrolled photo for student {}",
            currentUserId(),
            studentId
        )

        return mapOf(
            "message" to "Face embedding removed successfully",
            "studentId" to studentId
        )
    }

    private fun buildStudentSummary(
        student: User,
        studentEnrollments: List<com.secureattend.common.entity.CourseEnrollment>,
        courseMap: Map<UUID, Course>,
        facultyNames: Map<UUID, String>,
        sessionsByCourse: Map<UUID, List<com.secureattend.common.entity.Session>>,
        scansBySession: Map<UUID, List<com.secureattend.common.entity.Scan>>
    ): FacultyStudentSummary {
        val studentId = student.id!!
        val courseItems = buildCourseItems(
            studentId = studentId,
            studentEnrollments = studentEnrollments,
            courseMap = courseMap,
            facultyNames = facultyNames,
            sessionsByCourse = sessionsByCourse,
            scansBySession = scansBySession
        )

        val allDevices = deviceRegistrationRepository.findAllByStudentId(studentId)
            .sortedByDescending { it.registeredAt }
        val activeDevice = allDevices.firstOrNull { it.isActive }?.toDeviceInfo()

        return FacultyStudentSummary(
            id = studentId,
            rollNo = student.rollNo,
            fullName = student.fullName,
            username = student.username,
            email = student.email,
            fatherName = student.fatherName,
            branch = student.branch,
            section = student.section,
            year = student.year,
            semester = student.semester,
            status = student.status,
            faceEnrolled = faceEmbeddingRepository.existsByStudentId(studentId),
            deviceRegistered = activeDevice != null,
            profilePhotoVersion = student.profilePhotoUpdatedAt?.toEpochMilli(),
            activeDevice = activeDevice,
            deviceHistoryCount = allDevices.size,
            assignedCourses = courseItems
        )
    }

    private fun buildCourseItems(
        studentId: UUID,
        studentEnrollments: List<com.secureattend.common.entity.CourseEnrollment>,
        courseMap: Map<UUID, Course>,
        facultyNames: Map<UUID, String>,
        sessionsByCourse: Map<UUID, List<com.secureattend.common.entity.Session>>,
        scansBySession: Map<UUID, List<com.secureattend.common.entity.Scan>>
    ): List<FacultyStudentCourseItem> {
        return studentEnrollments.mapNotNull { enrollment ->
            val course = courseMap[enrollment.id.courseId] ?: return@mapNotNull null
            val cid = course.id!!
            val courseSessions = sessionsByCourse[cid].orEmpty()
            val enrolledAt = enrollment.enrolledAt
            var attended = 0
            var flagged = 0
            var total = 0
            for (sess in courseSessions) {
                val sid = sess.id ?: continue
                val studentScans = scansBySession[sid].orEmpty().filter { it.studentId == studentId }
                val isEligible = !sess.startedAt.isBefore(enrolledAt) || studentScans.isNotEmpty()
                if (!isEligible) continue
                total++
                if (studentScans.any { it.finalStatus == ScanStatus.PRESENT }) {
                    attended++
                } else if (studentScans.any { it.finalStatus == ScanStatus.FLAGGED }) {
                    flagged++
                }
            }
            val pct = if (total == 0) 100.0 else ((attended * 1000.0) / total).roundToInt() / 10.0

            FacultyStudentCourseItem(
                courseId = cid,
                courseCode = course.code,
                courseName = course.name,
                branch = course.branch,
                year = course.year,
                semester = course.semester,
                academicSession = course.academicSession,
                courseType = course.courseType,
                credits = course.credits,
                facultyName = course.facultyId?.let { facultyNames[it] },
                enrolledAt = enrollment.enrolledAt,
                attendedSessions = attended,
                flaggedSessions = flagged,
                totalSessions = total,
                attendancePercentage = pct
            )
        }.sortedBy { it.courseCode }
    }

    private fun DeviceRegistration.toDeviceInfo(): FacultyDeviceInfo {
        val parsed: Map<String, String> = if (!deviceInfo.isNullOrBlank()) {
            try {
                objectMapper.readValue(deviceInfo, object : TypeReference<Map<String, String>>() {})
            } catch (_: Exception) {
                emptyMap()
            }
        } else {
            emptyMap()
        }

        val platform = parsed["platform"]?.trim()
        val label = buildDeviceLabel(parsed, platform)
        val masked = if (fingerprintHash.length >= 12) {
            "${fingerprintHash.take(6)}••••${fingerprintHash.takeLast(6)}"
        } else {
            "••••"
        }

        return FacultyDeviceInfo(
            id = id!!,
            studentId = studentId,
            maskedFingerprint = masked,
            deviceLabel = label,
            platform = platform,
            deviceInfo = parsed,
            isActive = isActive,
            registeredAt = registeredAt,
            deactivatedAt = deactivatedAt
        )
    }

    private fun buildDeviceLabel(info: Map<String, String>, platform: String?): String {
        val normalizedPlatform = platform?.lowercase() ?: ""
        return when (normalizedPlatform) {
            "android" -> {
                val brand = info["brand"]?.replaceFirstChar { it.uppercase() }.orEmpty()
                val model = info["model"].orEmpty()
                val ver = info["version"]?.let { " • Android $it" }.orEmpty()
                "${listOf(brand, model).filter { it.isNotBlank() }.joinToString(" ").ifBlank { "Android Phone" }}$ver"
            }
            "ios" -> {
                val name = info["name"].orEmpty()
                val model = info["model"].orEmpty()
                val ver = info["systemVersion"]?.let { " • iOS $it" }.orEmpty()
                "${(name.ifBlank { model }).ifBlank { "iPhone / iPad" }}$ver"
            }
            "web" -> {
                val browser = info["browser"]?.replaceFirstChar { it.uppercase() } ?: "Web Browser"
                "$browser (Web Client)"
            }
            "windows" -> {
                val name = info["computerName"] ?: "Windows PC"
                "$name (Windows)"
            }
            else -> if (info.isNotEmpty()) info.values.first() else "Registered Hardware Device"
        }
    }
}
