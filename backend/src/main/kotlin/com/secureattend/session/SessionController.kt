package com.secureattend.session

import com.secureattend.common.entity.Session
import com.secureattend.common.entity.SessionStatus
import com.secureattend.common.entity.UserRole
import com.secureattend.common.exception.ForbiddenException
import com.secureattend.common.exception.ResourceAlreadyExistsException
import com.secureattend.common.exception.ResourceNotFoundException
import com.secureattend.common.exception.SessionClosedException
import com.secureattend.common.exception.ValidationException
import com.secureattend.common.repository.CourseRepository
import com.secureattend.common.repository.ScanRepository
import com.secureattend.common.repository.SessionRepository
import com.secureattend.common.repository.UserRepository
import jakarta.validation.Valid
import jakarta.validation.constraints.Max
import jakarta.validation.constraints.Min
import jakarta.validation.constraints.NotNull
import org.slf4j.LoggerFactory
import org.springframework.data.domain.Page
import org.springframework.data.domain.PageRequest
import org.springframework.http.HttpStatus
import org.springframework.messaging.simp.SimpMessagingTemplate
import org.springframework.security.core.context.SecurityContextHolder
import org.springframework.web.bind.annotation.*
import java.time.Instant
import java.util.UUID

// ---- DTOs ----

data class CreateSessionRequest(
    @field:NotNull val courseId: UUID,
    @field:NotNull val geofenceLat: Double,
    @field:NotNull val geofenceLon: Double,
    @field:Min(10) @field:Max(1000) val geofenceRadiusMeters: Int = 100,
    @field:Min(5) @field:Max(60) val qrRotationSeconds: Int = 10
)

data class SessionResponse(
    val id: UUID,
    val courseId: UUID,
    val courseCode: String? = null,
    val courseName: String? = null,
    val facultyId: UUID,
    val geofenceLat: Double,
    val geofenceLon: Double,
    val geofenceRadiusMeters: Int,
    val qrRotationSeconds: Int,
    val status: SessionStatus,
    val startedAt: Instant,
    val closedAt: Instant? = null,
    val attendanceSummary: AttendanceSummary? = null
)

data class AttendanceSummary(
    val present: Long,
    val flagged: Long,
    val rejected: Long,
    val total: Long
)

data class UpdateSessionSettingsRequest(
    val geofenceLat: Double? = null,
    val geofenceLon: Double? = null,
    @field:Min(10) @field:Max(1000) val geofenceRadiusMeters: Int? = null,
    @field:Min(5) @field:Max(60) val qrRotationSeconds: Int? = null
)

data class SessionListItem(
    val id: UUID,
    val courseCode: String,
    val courseName: String,
    val status: SessionStatus,
    val startedAt: Instant,
    val attendanceCount: Long,
    val geofenceLat: Double,
    val geofenceLon: Double,
    val geofenceRadiusMeters: Int,
    val qrRotationSeconds: Int
)

// ---- Controller ----

@RestController
@RequestMapping("/api/sessions")
class SessionController(
    private val sessionRepository: SessionRepository,
    private val courseRepository: CourseRepository,
    private val scanRepository: ScanRepository,
    private val userRepository: UserRepository,
    private val qrTokenService: QrTokenService,
    private val messagingTemplate: SimpMessagingTemplate
) {
    private val log = LoggerFactory.getLogger(javaClass)

    private fun currentUserId(): UUID =
        UUID.fromString(SecurityContextHolder.getContext().authentication.principal as String)

    private fun isCurrentAdmin(): Boolean =
        SecurityContextHolder.getContext().authentication.authorities.any { it.authority == "ROLE_ADMIN" }

    private fun verifySessionOwnership(session: Session) {
        if (isCurrentAdmin()) return
        val requesterId = currentUserId()
        if (session.facultyId == requesterId) return
        val course = courseRepository.findById(session.courseId).orElse(null)
        if (course?.facultyId == requesterId) return
        throw ForbiddenException("You do not have access to this session")
    }

    /**
     * FR-4: Create a session bound to a course + geofence.
     */
    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    fun createSession(@Valid @RequestBody request: CreateSessionRequest): SessionResponse {
        val facultyId = currentUserId()

        val course = courseRepository.findById(request.courseId)
            .orElseThrow { ResourceNotFoundException("Course", request.courseId.toString()) }

        if (!course.isActive) {
            throw ValidationException("courseId", "Cannot start session for an inactive course")
        }

        val user = userRepository.findById(facultyId)
            .orElseThrow { ResourceNotFoundException("User", facultyId.toString()) }

        // Only assigned faculty from the same branch (or admin) can create attendance session
        if (user.role == UserRole.FACULTY) {
            if (course.facultyId != facultyId) {
                val assignedFaculty = course.facultyId?.let { userRepository.findById(it).orElse(null) }
                val facultyMsg = if (assignedFaculty != null) "assigned to ${assignedFaculty.fullName}" else "not assigned to any faculty"
                throw ForbiddenException("Only the assigned faculty can conduct attendance for this course (course is $facultyMsg)")
            }

            val courseBranch = course.branch?.trim()
            val facultyBranch = user.branch?.trim()
            if (courseBranch.isNullOrBlank() || facultyBranch.isNullOrBlank() || !courseBranch.equals(facultyBranch, ignoreCase = true)) {
                throw ForbiddenException(
                    "You cannot conduct attendance for this course. Faculty branch '${user.branch}' does not match course branch '${course.branch}'. Faculty and course must belong to the same branch."
                )
            }
        }

        sessionRepository.findByCourseIdAndStatus(request.courseId, SessionStatus.ACTIVE)?.let {
            throw ResourceAlreadyExistsException("Active session for course", course.code)
        }

        val session = sessionRepository.save(
            Session(
                courseId = request.courseId,
                facultyId = facultyId,
                geofenceLat = request.geofenceLat,
                geofenceLon = request.geofenceLon,
                geofenceRadiusMeters = request.geofenceRadiusMeters,
                qrRotationSeconds = request.qrRotationSeconds
            )
        )

        qrTokenService.startRotation(session)

        log.info("Session created: {} for course {} by faculty {}", session.id, course.code, facultyId)
        return session.toResponse(course.code, course.name)
    }

    /**
     * FR-7: Close session — no scans accepted after closure.
     */
    @PatchMapping("/{sessionId}/close")
    fun closeSession(@PathVariable sessionId: UUID): SessionResponse {
        val session = sessionRepository.findById(sessionId)
            .orElseThrow { ResourceNotFoundException("Session", sessionId.toString()) }

        verifySessionOwnership(session)

        if (session.status == SessionStatus.CLOSED) {
            throw SessionClosedException(sessionId.toString())
        }

        session.status = SessionStatus.CLOSED
        session.closedAt = Instant.now()
        sessionRepository.save(session)

        qrTokenService.stopRotation(sessionId)

        val course = courseRepository.findById(session.courseId).orElse(null)
        log.info("Session closed: {}", sessionId)
        return session.toResponse(course?.code, course?.name, includeAttendance = true)
    }

    /**
     * Update QR rotation interval and/or geofencing settings for an active session.
     * Applies immediately to subsequent verification attempts without disrupting already-marked students.
     */
    @PatchMapping("/{sessionId}/settings")
    fun updateSessionSettings(
        @PathVariable sessionId: UUID,
        @Valid @RequestBody request: UpdateSessionSettingsRequest
    ): SessionResponse {
        val session = sessionRepository.findById(sessionId)
            .orElseThrow { ResourceNotFoundException("Session", sessionId.toString()) }

        verifySessionOwnership(session)

        if (session.status == SessionStatus.CLOSED) {
            throw SessionClosedException(sessionId.toString())
        }

        if (request.geofenceLat != null) {
            if (!request.geofenceLat.isFinite() || request.geofenceLat !in -90.0..90.0) {
                throw ValidationException("geofenceLat", "Latitude must be between -90 and 90")
            }
            session.geofenceLat = request.geofenceLat
        }
        if (request.geofenceLon != null) {
            if (!request.geofenceLon.isFinite() || request.geofenceLon !in -180.0..180.0) {
                throw ValidationException("geofenceLon", "Longitude must be between -180 and 180")
            }
            session.geofenceLon = request.geofenceLon
        }
        if (request.geofenceRadiusMeters != null) {
            session.geofenceRadiusMeters = request.geofenceRadiusMeters
        }
        val rotationChanged = request.qrRotationSeconds != null &&
            request.qrRotationSeconds != session.qrRotationSeconds
        if (request.qrRotationSeconds != null) {
            session.qrRotationSeconds = request.qrRotationSeconds
        }

        val saved = sessionRepository.save(session)
        if (rotationChanged) {
            qrTokenService.updateRotationInterval(sessionId, saved.qrRotationSeconds)
        }

        messagingTemplate.convertAndSend(
            "/topic/session/$sessionId/settings",
            mapOf(
                "sessionId" to sessionId.toString(),
                "geofenceLat" to saved.geofenceLat,
                "geofenceLon" to saved.geofenceLon,
                "geofenceRadiusMeters" to saved.geofenceRadiusMeters,
                "qrRotationSeconds" to saved.qrRotationSeconds
            )
        )

        val course = courseRepository.findById(saved.courseId).orElse(null)
        log.info(
            "Session settings updated: {} (rotation={}s, radius={}m, lat={}, lon={})",
            sessionId, saved.qrRotationSeconds, saved.geofenceRadiusMeters, saved.geofenceLat, saved.geofenceLon
        )
        return saved.toResponse(course?.code, course?.name, includeAttendance = true)
    }

    /**
     * FR-6: Returns the current QR token for a session (REST polling fallback / Display Mode bootstrap).
     */
    @GetMapping("/{sessionId}/qr-token")
    fun getCurrentQrToken(@PathVariable sessionId: UUID): Map<String, Any> {
        val session = sessionRepository.findById(sessionId)
            .orElseThrow { ResourceNotFoundException("Session", sessionId.toString()) }

        verifySessionOwnership(session)

        if (session.status == SessionStatus.CLOSED) {
            throw SessionClosedException(sessionId.toString())
        }

        val info = qrTokenService.getCurrentQrInfo(sessionId)
            ?: throw ResourceNotFoundException("QR token for active session", sessionId.toString())

        return mapOf(
            "token" to info.token,
            "qrId" to info.qrId,
            "rotationSeconds" to info.rotationSeconds,
            "expiresAt" to info.expiresAt,
            "sequenceNumber" to info.sequenceNumber
        )
    }

    @GetMapping("/{sessionId}")
    fun getSession(@PathVariable sessionId: UUID): SessionResponse {
        val session = sessionRepository.findById(sessionId)
            .orElseThrow { ResourceNotFoundException("Session", sessionId.toString()) }

        verifySessionOwnership(session)

        val course = courseRepository.findById(session.courseId).orElse(null)
        return session.toResponse(course?.code, course?.name, includeAttendance = true)
    }

    @GetMapping
    fun listSessions(
        @RequestParam(required = false) courseId: UUID?,
        @RequestParam(required = false) status: SessionStatus?,
        @RequestParam(defaultValue = "0") page: Int,
        @RequestParam(defaultValue = "20") size: Int
    ): Page<SessionListItem> {
        val facultyId = currentUserId()
        val pageable = PageRequest.of(page, size)

        val sessions = if (isCurrentAdmin()) {
            when {
                courseId != null && status != null -> sessionRepository.findByCourseIdAndStatus(courseId, status, pageable)
                courseId != null -> sessionRepository.findByCourseId(courseId, pageable)
                status != null -> sessionRepository.findByStatus(status, pageable)
                else -> sessionRepository.findAll(pageable)
            }
        } else {
            when {
                courseId != null && status != null -> sessionRepository.findByFacultyIdAndCourseIdAndStatus(facultyId, courseId, status, pageable)
                courseId != null -> sessionRepository.findByFacultyIdAndCourseId(facultyId, courseId, pageable)
                status != null -> sessionRepository.findByFacultyIdAndStatus(facultyId, status, pageable)
                else -> sessionRepository.findByFacultyId(facultyId, pageable)
            }
        }

        return sessions.map { session ->
            val course = courseRepository.findById(session.courseId).orElse(null)
            SessionListItem(
                id = session.id!!,
                courseCode = course?.code ?: "N/A",
                courseName = course?.name ?: "N/A",
                status = session.status,
                startedAt = session.startedAt,
                attendanceCount = scanRepository.countTotal(session.id),
                geofenceLat = session.geofenceLat,
                geofenceLon = session.geofenceLon,
                geofenceRadiusMeters = session.geofenceRadiusMeters,
                qrRotationSeconds = session.qrRotationSeconds
            )
        }
    }

    private fun Session.toResponse(
        courseCode: String? = null,
        courseName: String? = null,
        includeAttendance: Boolean = false
    ): SessionResponse {
        val summary = if (includeAttendance && id != null) {
            AttendanceSummary(
                present = scanRepository.countPresent(id),
                flagged = scanRepository.countFlagged(id),
                rejected = scanRepository.countRejected(id),
                total = scanRepository.countTotal(id)
            )
        } else null

        return SessionResponse(
            id = id!!,
            courseId = courseId,
            courseCode = courseCode,
            courseName = courseName,
            facultyId = facultyId,
            geofenceLat = geofenceLat,
            geofenceLon = geofenceLon,
            geofenceRadiusMeters = geofenceRadiusMeters,
            qrRotationSeconds = qrRotationSeconds,
            status = status,
            startedAt = startedAt,
            closedAt = closedAt,
            attendanceSummary = summary
        )
    }
}
