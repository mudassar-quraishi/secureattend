package com.secureattend.scan

import com.secureattend.common.entity.*
import com.secureattend.common.exception.*
import com.secureattend.common.repository.*
import com.secureattend.config.SecureAttendProperties
import com.secureattend.session.QrTokenService
import org.slf4j.LoggerFactory
import org.springframework.dao.DataIntegrityViolationException
import org.springframework.data.domain.Page
import org.springframework.data.domain.PageRequest
import org.springframework.http.MediaType
import org.springframework.http.ResponseEntity
import org.springframework.messaging.simp.SimpMessagingTemplate
import org.springframework.security.core.context.SecurityContextHolder
import org.springframework.web.bind.annotation.*
import org.springframework.web.multipart.MultipartFile
import java.time.Instant
import java.util.UUID
import kotlin.math.roundToInt

// ---- Response DTOs ----

data class LayerResultResponse(
    val layer: String,
    val passed: Boolean,
    val score: Double? = null,
    val detail: String
)

data class ScanResponse(
    val scanId: UUID,
    val sessionId: UUID,
    val finalStatus: ScanStatus,
    val layerResults: List<LayerResultResponse>,
    val submittedAt: Instant
)

data class AttendanceListItem(
    val scanId: UUID,
    val studentId: UUID,
    val studentName: String,
    val studentEmail: String,
    val finalStatus: ScanStatus,
    val submittedAt: Instant,
    val layerResults: List<LayerResultResponse>
)

data class CheckLocationRequest(
    val sessionId: UUID,
    val latitude: Double,
    val longitude: Double
)

data class CheckLocationResponse(
    val sessionId: UUID,
    val withinGeofence: Boolean,
    val radiusMeters: Int,
    val message: String
)

// ---- Controller ----

@RestController
@RequestMapping("/api/scan")
class ScanController(
    private val fusionPipeline: FusionPipeline,
    private val sessionRepository: SessionRepository,
    private val scanRepository: ScanRepository,
    private val scanLayerResultRepository: ScanLayerResultRepository,
    private val reviewQueueRepository: ReviewQueueRepository,
    private val facePhotoRepository: FacePhotoRepository,
    private val anomalyScanFeatureRepository: AnomalyScanFeatureRepository,
    private val userRepository: UserRepository,
    private val courseRepository: CourseRepository,
    private val courseEnrollmentRepository: CourseEnrollmentRepository,
    private val qrTokenService: QrTokenService,
    private val messagingTemplate: SimpMessagingTemplate,
    private val props: SecureAttendProperties
) {
    private val log = LoggerFactory.getLogger(javaClass)

    private fun currentUserId(): UUID =
        UUID.fromString(SecurityContextHolder.getContext().authentication.principal as String)

    private fun studentSafeLayerDetail(layerName: String, passed: Boolean, detail: String): String {
        return if (layerName == "GEOFENCE") {
            if (passed) "Inside classroom geofence" else "Outside classroom geofence"
        } else {
            detail
        }
    }

    @GetMapping("/my-history")
    fun getMyHistory(): List<Map<String, Any>> {
        val studentId = currentUserId()
        val scans = scanRepository.findByStudentId(studentId)
        return scans.sortedByDescending { it.submittedAt }.map { scan ->
            val session = sessionRepository.findById(scan.sessionId).orElse(null)
            val course = session?.let { courseRepository.findById(it.courseId).orElse(null) }
            val scanId = scan.id!!
            val layerResults = scanLayerResultRepository.findByScanId(scanId)
            mapOf(
                "scanId" to scanId,
                "sessionId" to scan.sessionId,
                "courseCode" to (course?.code ?: "Unknown"),
                "courseName" to (course?.name ?: "Unknown"),
                "finalStatus" to scan.finalStatus.name,
                "submittedAt" to scan.submittedAt,
                "layerResults" to layerResults.map {
                    mapOf(
                        "layer" to it.layerName,
                        "passed" to it.passed,
                        "score" to it.score,
                        "detail" to studentSafeLayerDetail(it.layerName, it.passed, it.detail ?: "")
                    )
                }
            )
        }
    }

    @GetMapping("/my-dashboard")
    fun getMyDashboard(): Map<String, Any> {
        val studentId = currentUserId()
        val enrollments = courseEnrollmentRepository.findByIdStudentId(studentId)
        val enrollmentByCourse = enrollments.associateBy { it.id.courseId }
        val courseIds = enrollments.map { it.id.courseId }
        val courses = if (courseIds.isEmpty()) emptyList() else courseRepository.findAllById(courseIds).filter { it.isActive }

        val studentScans = scanRepository.findByStudentId(studentId)
        val presentSessionIds = studentScans.filter { it.finalStatus == ScanStatus.PRESENT }.map { it.sessionId }.toSet()
        val flaggedSessionIds = studentScans.filter { it.finalStatus == ScanStatus.FLAGGED }.map { it.sessionId }.toSet() - presentSessionIds
        val scannedSessionIds = studentScans.map { it.sessionId }.toSet()

        var overallAttended = 0
        var overallTotal = 0
        val activeSessions = mutableListOf<Map<String, Any?>>()

        val courseSummaries = courses.map { course ->
            val cId = course.id!!
            val enrolledAt = enrollmentByCourse[cId]?.enrolledAt
            val sessions = sessionRepository.findByCourseIdOrderByStartedAtAsc(cId)
            val eligibleSessions = sessions.filter { sess ->
                enrolledAt == null || !sess.startedAt.isBefore(enrolledAt) || sess.id in scannedSessionIds
            }
            val total = eligibleSessions.size
            val attended = eligibleSessions.count { it.id in presentSessionIds }
            val flagged = eligibleSessions.count { it.id in flaggedSessionIds }
            overallAttended += attended
            overallTotal += total

            val live = sessions.firstOrNull { it.status == SessionStatus.ACTIVE }
            val faculty = course.facultyId?.let { userRepository.findById(it).orElse(null) }
            if (live != null) {
                activeSessions += mapOf(
                    "sessionId" to live.id,
                    "courseId" to cId,
                    "courseCode" to course.code,
                    "courseName" to course.name,
                    "facultyName" to (faculty?.fullName ?: "Faculty"),
                    "startedAt" to live.startedAt,
                    "geofenceRadiusMeters" to live.geofenceRadiusMeters,
                    "qrRotationSeconds" to live.qrRotationSeconds,
                    "alreadyMarked" to (live.id in presentSessionIds || live.id in flaggedSessionIds)
                )
            }

            val pct = if (total == 0) 100.0 else ((attended * 1000.0 / total).roundToInt() / 10.0)
            mapOf(
                "courseId" to cId,
                "courseCode" to course.code,
                "courseName" to course.name,
                "branch" to (course.branch ?: ""),
                "facultyName" to (faculty?.fullName ?: "Unassigned"),
                "attendedSessions" to attended,
                "flaggedSessions" to flagged,
                "totalSessions" to total,
                "attendancePercentage" to pct,
                "hasActiveSession" to (live != null),
                "activeSessionId" to live?.id
            )
        }

        val overallPct = if (overallTotal == 0) 100.0 else ((overallAttended * 1000.0 / overallTotal).roundToInt() / 10.0)
        return mapOf(
            "overallPercentage" to overallPct,
            "totalAttended" to overallAttended,
            "totalSessions" to overallTotal,
            "courses" to courseSummaries,
            "activeSessions" to activeSessions
        )
    }

    /**
     * Validates a student's fetched GPS coordinates against an active session's current geofence
     * without exposing the raw classroom center coordinates to the student client.
     */
    @PostMapping("/check-location")
    fun checkLocation(@RequestBody request: CheckLocationRequest): CheckLocationResponse {
        val studentId = currentUserId()
        if (!request.latitude.isFinite() || request.latitude !in -90.0..90.0) {
            throw ValidationException("latitude", "Latitude must be between -90 and 90")
        }
        if (!request.longitude.isFinite() || request.longitude !in -180.0..180.0) {
            throw ValidationException("longitude", "Longitude must be between -180 and 180")
        }

        val session = sessionRepository.findById(request.sessionId)
            .orElseThrow { ResourceNotFoundException("Session", request.sessionId.toString()) }

        if (session.status == SessionStatus.CLOSED) {
            throw SessionClosedException(request.sessionId.toString())
        }

        if (!courseEnrollmentRepository.existsByIdStudentIdAndIdCourseId(studentId, session.courseId)) {
            throw NotEnrolledException("You are not enrolled in this course.")
        }

        val distance = FusionPipeline.haversineDistance(
            session.geofenceLat, session.geofenceLon,
            request.latitude, request.longitude
        )
        val within = distance <= session.geofenceRadiusMeters
        val message = if (within) {
            "Within classroom geofence"
        } else {
            "Outside classroom geofence"
        }
        return CheckLocationResponse(
            sessionId = request.sessionId,
            withinGeofence = within,
            radiusMeters = session.geofenceRadiusMeters,
            message = message
        )
    }

    /**
     * FR-8 through FR-13: Core attendance verification endpoint.
     */
    @PostMapping("/verify", consumes = [MediaType.MULTIPART_FORM_DATA_VALUE])
    fun verify(
        @RequestParam("qrToken") qrToken: String,
        @RequestParam("deviceFingerprint") deviceFingerprint: String,
        @RequestParam("latitude") latitude: Double,
        @RequestParam("longitude") longitude: Double,
        @RequestParam("faceFrame") faceFrame: MultipartFile
    ): ScanResponse {
        val studentId = currentUserId()

        if (faceFrame.isEmpty) {
            throw ValidationException("faceFrame", "Face capture image is required")
        }

        val (sessionId, resolvedToken) = qrTokenService.resolveQrToken(qrToken)
            ?: throw ValidationException("qrToken", "Invalid or expired QR code / QR ID")

        val session = sessionRepository.findById(sessionId)
            .orElseThrow { ResourceNotFoundException("Session", sessionId.toString()) }

        if (session.status == SessionStatus.CLOSED) {
            throw SessionClosedException(sessionId.toString())
        }

        if (!courseEnrollmentRepository.existsByIdStudentIdAndIdCourseId(studentId, session.courseId)) {
            throw NotEnrolledException("You are not enrolled in this course.")
        }

        scanRepository.findAcceptedScan(sessionId, studentId)?.let {
            throw AlreadyAttendedException(sessionId.toString())
        }

        val input = ScanInput(
            studentId = studentId,
            qrToken = resolvedToken,
            deviceFingerprint = deviceFingerprint,
            latitude = latitude,
            longitude = longitude,
            faceFrameBytes = faceFrame.bytes
        )

        val fusionResult = fusionPipeline.execute(input, sessionId, session)

        val scan = try {
            scanRepository.save(
                Scan(
                    sessionId = sessionId,
                    studentId = studentId,
                    finalStatus = fusionResult.finalStatus,
                    deviceFingerprint = deviceFingerprint,
                    locationLat = latitude,
                    locationLon = longitude
                )
            )
        } catch (ex: DataIntegrityViolationException) {
            throw AlreadyAttendedException(sessionId.toString())
        }

        // Persist review selfie in database when configured (survives stateless container restarts)
        if (props.storage.saveReviewPhotos && fusionResult.finalStatus != ScanStatus.REJECTED) {
            try {
                facePhotoRepository.save(
                    FacePhoto(
                        photoType = FacePhotoType.SCAN,
                        referenceId = scan.id!!,
                        contentType = faceFrame.contentType ?: MediaType.IMAGE_JPEG_VALUE,
                        imageBytes = faceFrame.bytes
                    )
                )
            } catch (e: Exception) {
                log.warn("Could not save scan face photo to database: {}", e.message)
            }
        }

        fusionResult.layerResults.forEach { layer ->
            scanLayerResultRepository.save(
                ScanLayerResult(
                    scanId = scan.id!!,
                    layerName = layer.layerName,
                    passed = layer.passed,
                    score = layer.score,
                    detail = layer.detail
                )
            )
        }

        // Persist anomaly features for future scans (replaces volatile ML RAM state)
        fusionResult.recordedFeatures?.let { f ->
            try {
                anomalyScanFeatureRepository.save(
                    AnomalyScanFeature(
                        scanId = scan.id!!,
                        studentId = studentId,
                        timeOfDay = f.timeOfDay,
                        dayOfWeek = f.dayOfWeek,
                        locationLat = f.latitude,
                        locationLon = f.longitude,
                        faceSimilarity = f.faceSimilarity,
                        anomalyScore = f.anomalyScore
                    )
                )
            } catch (e: Exception) {
                log.warn("Could not persist anomaly scan features: {}", e.message)
            }
        }

        if (fusionResult.finalStatus == ScanStatus.FLAGGED) {
            reviewQueueRepository.save(
                ReviewQueueEntry(
                    scanId = scan.id!!,
                    flaggedReason = fusionResult.flaggedReason ?: "Flagged by verification pipeline"
                )
            )
            log.info("[SCAN:{}] FLAGGED — reason: {}", scan.id, fusionResult.flaggedReason)
        }

        val student = userRepository.findById(studentId).orElse(null)
        messagingTemplate.convertAndSend(
            "/topic/session/$sessionId/attendance",
            mapOf(
                "scanId" to scan.id,
                "studentName" to (student?.fullName ?: "Unknown"),
                "finalStatus" to fusionResult.finalStatus.name,
                "submittedAt" to scan.submittedAt
            )
        )

        log.info("[SCAN:{}] Final: {} for student {} in session {}",
            scan.id, fusionResult.finalStatus, studentId, sessionId)

        return ScanResponse(
            scanId = scan.id!!,
            sessionId = sessionId,
            finalStatus = fusionResult.finalStatus,
            layerResults = fusionResult.layerResults.map { it.toStudentResponse() },
            submittedAt = scan.submittedAt
        )
    }

    @GetMapping("/{scanId}/face-image", produces = [MediaType.IMAGE_JPEG_VALUE])
    fun getScanFaceImage(@PathVariable scanId: UUID): ResponseEntity<ByteArray> {
        val isAdmin = SecurityContextHolder.getContext().authentication.authorities.any {
            it.authority == "ROLE_ADMIN"
        }
        if (!isAdmin) {
            val requesterId = currentUserId()
            val scan = scanRepository.findById(scanId).orElse(null)
                ?: return ResponseEntity.notFound().build()
            val session = sessionRepository.findById(scan.sessionId).orElse(null)
            val course = session?.let { courseRepository.findById(it.courseId).orElse(null) }
            if (session == null || (session.facultyId != requesterId && course?.facultyId != requesterId)) {
                throw ForbiddenException("You do not have access to this scan photo")
            }
        }
        val photo = facePhotoRepository.findByPhotoTypeAndReferenceId(FacePhotoType.SCAN, scanId)
            ?: return ResponseEntity.notFound().build()
        return ResponseEntity.ok()
            .contentType(MediaType.parseMediaType(photo.contentType))
            .body(photo.imageBytes)
    }

    private fun LayerResult.toStudentResponse() = LayerResultResponse(
        layer = layerName,
        passed = passed,
        score = score,
        detail = studentSafeLayerDetail(layerName, passed, detail)
    )
}

// ---- Attendance Listing (used by SessionController) ----

@RestController
@RequestMapping("/api/sessions")
class AttendanceController(
    private val sessionRepository: SessionRepository,
    private val courseRepository: CourseRepository,
    private val scanRepository: ScanRepository,
    private val scanLayerResultRepository: ScanLayerResultRepository,
    private val userRepository: UserRepository
) {
    private fun currentUserId(): UUID =
        UUID.fromString(SecurityContextHolder.getContext().authentication.principal as String)

    private fun isCurrentAdmin(): Boolean =
        SecurityContextHolder.getContext().authentication.authorities.any { it.authority == "ROLE_ADMIN" }

    @GetMapping("/{sessionId}/attendance")
    fun getAttendance(
        @PathVariable sessionId: UUID,
        @RequestParam(required = false) status: ScanStatus?,
        @RequestParam(defaultValue = "0") page: Int,
        @RequestParam(defaultValue = "50") size: Int
    ): Page<AttendanceListItem> {
        val session = sessionRepository.findById(sessionId)
            .orElseThrow { ResourceNotFoundException("Session", sessionId.toString()) }

        if (!isCurrentAdmin()) {
            val requesterId = currentUserId()
            val course = courseRepository.findById(session.courseId).orElse(null)
            if (session.facultyId != requesterId && course?.facultyId != requesterId) {
                throw ForbiddenException("You do not have access to this session's attendance")
            }
        }

        val pageable = PageRequest.of(page, size)
        val scans = if (status != null) {
            scanRepository.findBySessionIdAndFinalStatus(sessionId, status, pageable)
        } else {
            scanRepository.findBySessionId(sessionId, pageable)
        }

        return scans.map { scan ->
            val student = userRepository.findById(scan.studentId).orElse(null)
            val layerResults = scanLayerResultRepository.findByScanId(scan.id!!)

            AttendanceListItem(
                scanId = scan.id,
                studentId = scan.studentId,
                studentName = student?.fullName ?: "Unknown",
                studentEmail = student?.email ?: "Unknown",
                finalStatus = scan.finalStatus,
                submittedAt = scan.submittedAt,
                layerResults = layerResults.map {
                    LayerResultResponse(
                        layer = it.layerName,
                        passed = it.passed,
                        score = it.score,
                        detail = it.detail ?: ""
                    )
                }
            )
        }
    }
}
