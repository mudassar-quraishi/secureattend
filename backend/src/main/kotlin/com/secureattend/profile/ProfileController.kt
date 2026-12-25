package com.secureattend.profile

import com.secureattend.auth.UserResponse
import com.secureattend.common.entity.FacePhoto
import com.secureattend.common.entity.FacePhotoType
import com.secureattend.common.entity.ProfileChangeRequest
import com.secureattend.common.entity.ProfileChangeStatus
import com.secureattend.common.entity.User
import com.secureattend.common.entity.UserRole
import com.secureattend.common.exception.ForbiddenException
import com.secureattend.common.exception.ResourceAlreadyExistsException
import com.secureattend.common.exception.ResourceNotFoundException
import com.secureattend.common.exception.ValidationException
import com.secureattend.common.repository.CourseEnrollmentRepository
import com.secureattend.common.repository.CourseRepository
import com.secureattend.common.repository.FacePhotoRepository
import com.secureattend.common.repository.ProfileChangeRequestRepository
import com.secureattend.common.repository.UserRepository
import jakarta.transaction.Transactional
import org.slf4j.LoggerFactory
import org.springframework.http.CacheControl
import org.springframework.http.MediaType
import org.springframework.http.ResponseEntity
import org.springframework.security.core.context.SecurityContextHolder
import org.springframework.stereotype.Service
import org.springframework.web.bind.annotation.*
import java.time.Instant
import java.util.Base64
import java.util.UUID
import java.util.concurrent.TimeUnit

// ---- DTOs ----

data class UpdateMyProfileRequest(
    val fullName: String? = null,
    val username: String? = null,
    val fatherName: String? = null,
    val branch: String? = null,
    val section: String? = null,
    val rollNo: String? = null,
    val employeeId: String? = null,
    val year: Int? = null,
    val semester: Int? = null,
    val profilePhotoBase64: String? = null,
    val profilePhotoContentType: String? = null,
    val removeProfilePhoto: Boolean = false
)

data class ReviewProfileChangeBody(
    val reviewNote: String? = null
)

data class FieldDiff(
    val field: String,
    val label: String,
    val currentValue: String?,
    val requestedValue: String?
)

data class ProfileChangeItemResponse(
    val id: UUID,
    val userId: UUID,
    val userEmail: String,
    val userFullName: String,
    val userUsername: String? = null,
    val userPhotoVersion: Long? = null,
    val targetRole: UserRole,
    val status: ProfileChangeStatus,
    val fullName: String? = null,
    val username: String? = null,
    val fatherName: String? = null,
    val branch: String? = null,
    val section: String? = null,
    val rollNo: String? = null,
    val employeeId: String? = null,
    val year: Int? = null,
    val semester: Int? = null,
    val hasPhotoChange: Boolean = false,
    val removePhoto: Boolean = false,
    val changes: List<FieldDiff>,
    val reviewedBy: UUID? = null,
    val reviewedByName: String? = null,
    val reviewedAt: Instant? = null,
    val reviewNote: String? = null,
    val createdAt: Instant
)

data class MyProfileResponse(
    val user: UserResponse,
    val appliedImmediately: Boolean = false,
    val pendingRequest: ProfileChangeItemResponse? = null,
    val lastReviewedRequest: ProfileChangeItemResponse? = null,
    val message: String? = null
)

// ---- Service ----

@Service
class ProfileService(
    private val userRepository: UserRepository,
    private val profileChangeRequestRepository: ProfileChangeRequestRepository,
    private val facePhotoRepository: FacePhotoRepository,
    private val courseRepository: CourseRepository,
    private val courseEnrollmentRepository: CourseEnrollmentRepository
) {
    private val log = LoggerFactory.getLogger(javaClass)
    private val usernamePattern = Regex("^[a-zA-Z0-9_]{3,30}$")
    private val digitsPattern = Regex("^[0-9]+$")
    private val employeeIdPattern = Regex("^[A-Za-z0-9][A-Za-z0-9._/-]{1,49}$")
    private val maxPhotoBytes = 2 * 1024 * 1024

    private data class ValidatedPhoto(
        val bytes: ByteArray,
        val contentType: String
    )

    private data class SanitizedChanges(
        val fullName: String? = null,
        val username: String? = null,
        val fatherName: String? = null,
        val branch: String? = null,
        val section: String? = null,
        val rollNo: String? = null,
        val employeeId: String? = null,
        val year: Int? = null,
        val semester: Int? = null,
        val newPhoto: ValidatedPhoto? = null,
        val removePhoto: Boolean = false
    ) {
        fun hasAnyChange(): Boolean =
            fullName != null ||
                username != null ||
                fatherName != null ||
                branch != null ||
                section != null ||
                rollNo != null ||
                employeeId != null ||
                year != null ||
                semester != null ||
                newPhoto != null ||
                removePhoto
    }

    fun getMyProfile(userId: UUID): MyProfileResponse {
        val user = findUserOrThrow(userId)
        val history = profileChangeRequestRepository.findByUserIdOrderByCreatedAtDesc(userId)
        val pending = history.firstOrNull { it.status == ProfileChangeStatus.PENDING }
        val lastReviewed = history.firstOrNull {
            it.status == ProfileChangeStatus.APPROVED || it.status == ProfileChangeStatus.REJECTED
        }
        return MyProfileResponse(
            user = user.toUserResponse(),
            pendingRequest = pending?.toItemResponse(user),
            lastReviewedRequest = lastReviewed?.toItemResponse(user)
        )
    }

    @Transactional
    fun submitOrApplyProfileUpdate(userId: UUID, body: UpdateMyProfileRequest): MyProfileResponse {
        val user = findUserOrThrow(userId)
        val changes = validateAndExtractChanges(user, body)
        if (!changes.hasAnyChange()) {
            throw ValidationException("profile", "No changes detected compared to your current profile")
        }

        // Admin updates take effect immediately without approval.
        if (user.role == UserRole.ADMIN) {
            applyChangesToUser(user, changes)
            val savedUser = userRepository.save(user)
            log.info("Admin {} updated own profile immediately", savedUser.email)
            return MyProfileResponse(
                user = savedUser.toUserResponse(),
                appliedImmediately = true,
                message = "Administrator profile updated immediately."
            )
        }

        // Supersede any existing PENDING request so the user has at most one active request.
        val existingPending = profileChangeRequestRepository.findByUserIdOrderByCreatedAtDesc(userId)
            .filter { it.status == ProfileChangeStatus.PENDING }
        val now = Instant.now()
        for (old in existingPending) {
            old.status = ProfileChangeStatus.CANCELLED
            old.updatedAt = now
            old.id?.let { facePhotoRepository.deleteByPhotoTypeAndReferenceId(FacePhotoType.PROFILE_PENDING, it) }
            profileChangeRequestRepository.save(old)
        }

        val request = profileChangeRequestRepository.save(
            ProfileChangeRequest(
                userId = userId,
                targetRole = user.role,
                status = ProfileChangeStatus.PENDING,
                fullName = changes.fullName,
                username = changes.username,
                fatherName = changes.fatherName,
                branch = changes.branch,
                section = changes.section,
                rollNo = changes.rollNo,
                employeeId = changes.employeeId,
                year = changes.year,
                semester = changes.semester,
                hasPhotoChange = changes.newPhoto != null,
                removePhoto = changes.removePhoto,
                createdAt = now,
                updatedAt = now
            )
        )

        changes.newPhoto?.let { photo ->
            upsertPhoto(FacePhotoType.PROFILE_PENDING, request.id!!, photo.contentType, photo.bytes, now)
        }

        val approverMsg = if (user.role == UserRole.FACULTY) {
            "Profile update request submitted for administrator approval."
        } else {
            "Profile update request submitted for faculty or administrator approval."
        }
        log.info("User {} ({}) submitted profile change request {}", user.email, user.role, request.id)

        return MyProfileResponse(
            user = user.toUserResponse(),
            appliedImmediately = false,
            pendingRequest = request.toItemResponse(user),
            message = approverMsg
        )
    }

    @Transactional
    fun cancelMyPendingRequest(userId: UUID): MyProfileResponse {
        val user = findUserOrThrow(userId)
        val pending = profileChangeRequestRepository.findFirstByUserIdAndStatusOrderByCreatedAtDesc(
            userId,
            ProfileChangeStatus.PENDING
        ) ?: throw ResourceNotFoundException("Pending profile change request", userId.toString())

        pending.status = ProfileChangeStatus.CANCELLED
        pending.updatedAt = Instant.now()
        pending.id?.let { facePhotoRepository.deleteByPhotoTypeAndReferenceId(FacePhotoType.PROFILE_PENDING, it) }
        profileChangeRequestRepository.save(pending)
        return getMyProfile(userId).copy(user = user.toUserResponse(), message = "Pending profile request withdrawn.")
    }

    fun getProfilePhoto(userId: UUID): FacePhoto? =
        facePhotoRepository.findByPhotoTypeAndReferenceId(FacePhotoType.PROFILE, userId)

    fun getPendingProfilePhoto(
        requestId: UUID,
        requesterId: UUID,
        isAdmin: Boolean,
        isFaculty: Boolean
    ): FacePhoto? {
        val req = findRequestOrThrow(requestId)
        val allowed = when {
            req.userId == requesterId -> true
            isAdmin -> true
            isFaculty -> req.targetRole == UserRole.STUDENT && isFacultyAssignedToStudent(requesterId, req.userId)
            else -> false
        }
        if (!allowed) {
            throw ForbiddenException("You do not have permission to view this pending profile photo")
        }
        return facePhotoRepository.findByPhotoTypeAndReferenceId(FacePhotoType.PROFILE_PENDING, requestId)
    }

    fun listForAdmin(): List<ProfileChangeItemResponse> {
        val pending = profileChangeRequestRepository.findByStatusOrderByCreatedAtAsc(ProfileChangeStatus.PENDING)
        return enrichResponses(pending)
    }

    fun listForFaculty(requesterId: UUID, isAdmin: Boolean): List<ProfileChangeItemResponse> {
        if (isAdmin) {
            val allStudentPending = profileChangeRequestRepository.findByStatusAndTargetRoleOrderByCreatedAtAsc(
                ProfileChangeStatus.PENDING,
                UserRole.STUDENT
            )
            return enrichResponses(allStudentPending)
        }

        val scopedCourses = courseRepository.findByFacultyIdAndIsActiveTrue(requesterId)
        if (scopedCourses.isEmpty()) return emptyList()

        val courseIds = scopedCourses.mapNotNull { it.id }
        val studentIds = courseEnrollmentRepository.findByIdCourseIdIn(courseIds)
            .map { it.id.studentId }
            .distinct()
        if (studentIds.isEmpty()) return emptyList()

        val pending = profileChangeRequestRepository.findByStatusAndTargetRoleAndUserIdInOrderByCreatedAtAsc(
            ProfileChangeStatus.PENDING,
            UserRole.STUDENT,
            studentIds
        )
        return enrichResponses(pending)
    }

    @Transactional
    fun reviewByAdmin(requestId: UUID, reviewerId: UUID, approve: Boolean, note: String?): ProfileChangeItemResponse {
        val req = findRequestOrThrow(requestId)
        return decideRequest(req, reviewerId, approve, note)
    }

    @Transactional
    fun reviewByFaculty(
        requestId: UUID,
        reviewerId: UUID,
        isAdmin: Boolean,
        approve: Boolean,
        note: String?
    ): ProfileChangeItemResponse {
        val req = findRequestOrThrow(requestId)
        if (req.targetRole != UserRole.STUDENT) {
            throw ForbiddenException("Faculty profile updates can only be reviewed by an administrator")
        }
        if (!isAdmin && !isFacultyAssignedToStudent(reviewerId, req.userId)) {
            throw ForbiddenException("You can only review profile requests for students enrolled in your active courses")
        }
        return decideRequest(req, reviewerId, approve, note)
    }

    private fun isFacultyAssignedToStudent(facultyId: UUID, studentId: UUID): Boolean {
        val scopedCourseIds = courseRepository.findByFacultyIdAndIsActiveTrue(facultyId).mapNotNull { it.id }.toSet()
        val studentEnrollments = courseEnrollmentRepository.findByIdStudentId(studentId).map { it.id.courseId }.toSet()
        return scopedCourseIds.intersect(studentEnrollments).isNotEmpty()
    }

    private fun decideRequest(
        req: ProfileChangeRequest,
        reviewerId: UUID,
        approve: Boolean,
        note: String?
    ): ProfileChangeItemResponse {
        if (req.status != ProfileChangeStatus.PENDING) {
            throw ValidationException("status", "Request is already ${req.status.name.lowercase()}")
        }
        val user = findUserOrThrow(req.userId)
        val now = Instant.now()
        val reqId = req.id!!

        if (approve) {
            req.username?.takeIf { it != user.username }?.let { nextUsername ->
                val owner = userRepository.findByUsername(nextUsername)
                if (owner != null && owner.id != user.id) {
                    throw ResourceAlreadyExistsException("Username", nextUsername)
                }
            }
            req.employeeId?.takeIf { !it.equals(user.employeeId ?: "", ignoreCase = true) }?.let { nextEmpId ->
                val owner = userRepository.findByEmployeeIdIgnoreCase(nextEmpId)
                if (owner != null && owner.id != user.id) {
                    throw ResourceAlreadyExistsException("Employee ID", nextEmpId)
                }
            }
            val pendingPhoto = if (req.hasPhotoChange) {
                facePhotoRepository.findByPhotoTypeAndReferenceId(FacePhotoType.PROFILE_PENDING, reqId)
                    ?.let { ValidatedPhoto(it.imageBytes, it.contentType) }
            } else {
                null
            }
            applyChangesToUser(
                user,
                SanitizedChanges(
                    fullName = req.fullName,
                    username = req.username,
                    fatherName = req.fatherName,
                    branch = req.branch,
                    section = req.section,
                    rollNo = req.rollNo,
                    employeeId = req.employeeId,
                    year = req.year,
                    semester = req.semester,
                    newPhoto = pendingPhoto,
                    removePhoto = req.removePhoto && !req.hasPhotoChange
                )
            )
            userRepository.save(user)
            req.status = ProfileChangeStatus.APPROVED
        } else {
            req.status = ProfileChangeStatus.REJECTED
        }

        facePhotoRepository.deleteByPhotoTypeAndReferenceId(FacePhotoType.PROFILE_PENDING, reqId)
        req.reviewedBy = reviewerId
        req.reviewedAt = now
        req.reviewNote = note?.trim()?.takeIf { it.isNotEmpty() }?.take(500)
        req.updatedAt = now
        val saved = profileChangeRequestRepository.save(req)
        val reviewer = userRepository.findById(reviewerId).orElse(null)

        log.info(
            "Reviewer {} {} profile change request {} for {} ({})",
            reviewerId,
            saved.status,
            saved.id,
            user.email,
            user.role
        )
        return saved.toItemResponse(user, reviewer?.fullName)
    }

    private fun validateAndExtractChanges(user: User, body: UpdateMyProfileRequest): SanitizedChanges {
        val nextFullName = body.fullName?.trim()?.let { trimmed ->
            if (trimmed.isEmpty()) throw ValidationException("fullName", "Full name cannot be blank")
            if (trimmed != user.fullName) trimmed else null
        }

        val nextUsername = body.username?.trim()?.lowercase()?.let { normalized ->
            if (normalized.isEmpty()) {
                throw ValidationException("username", "Username cannot be blank")
            }
            if (!usernamePattern.matches(normalized)) {
                throw ValidationException(
                    "username",
                    "Username must be 3-30 characters and contain only letters, numbers, and underscores"
                )
            }
            if (normalized != (user.username ?: "")) {
                val existing = userRepository.findByUsername(normalized)
                if (existing != null && existing.id != user.id) {
                    throw ResourceAlreadyExistsException("Username", normalized)
                }
                normalized
            } else {
                null
            }
        }

        val nextFatherName = if (user.role != UserRole.FACULTY) {
            body.fatherName?.trim()?.let { trimmed ->
                if (trimmed.isEmpty() && user.role != UserRole.ADMIN) {
                    throw ValidationException("fatherName", "Father's name cannot be blank")
                }
                val currentVal = user.fatherName ?: ""
                if (trimmed.isNotEmpty() && trimmed != currentVal) trimmed else null
            }
        } else {
            null
        }

        var nextBranch: String? = null
        var nextSection: String? = null
        var nextRollNo: String? = null
        var nextEmployeeId: String? = null
        var nextYear: Int? = null
        var nextSemester: Int? = null

        if (user.role == UserRole.FACULTY || user.role == UserRole.STUDENT) {
            nextBranch = body.branch?.trim()?.let { trimmed ->
                if (trimmed.isEmpty()) throw ValidationException("branch", "Branch / department cannot be blank")
                if (trimmed != (user.branch ?: "")) trimmed else null
            }
        }

        if (user.role == UserRole.FACULTY) {
            nextEmployeeId = body.employeeId?.trim()?.let { trimmed ->
                if (trimmed.isEmpty()) throw ValidationException("employeeId", "Employee ID cannot be blank")
                if (!employeeIdPattern.matches(trimmed)) {
                    throw ValidationException(
                        "employeeId",
                        "Employee ID must be 2-50 characters using letters, numbers, -, _, ., or /"
                    )
                }
                if (!trimmed.equals(user.employeeId ?: "", ignoreCase = true)) {
                    val existing = userRepository.findByEmployeeIdIgnoreCase(trimmed)
                    if (existing != null && existing.id != user.id) {
                        throw ResourceAlreadyExistsException("Employee ID", trimmed)
                    }
                    trimmed
                } else if (trimmed != user.employeeId) {
                    trimmed
                } else {
                    null
                }
            }
        }

        if (user.role == UserRole.STUDENT) {
            nextSection = body.section?.trim()?.let { trimmed ->
                if (trimmed.isEmpty()) throw ValidationException("section", "Section cannot be blank")
                if (trimmed != (user.section ?: "")) trimmed else null
            }
            nextRollNo = body.rollNo?.trim()?.let { trimmed ->
                if (trimmed.isEmpty()) throw ValidationException("rollNo", "Roll number cannot be blank")
                if (!digitsPattern.matches(trimmed)) {
                    throw ValidationException("rollNo", "Roll number must contain digits only")
                }
                if (trimmed != (user.rollNo ?: "")) trimmed else null
            }
            nextYear = body.year?.let { yr ->
                if (yr !in 1..4) throw ValidationException("year", "Year must be between 1 and 4")
                if (yr != user.year) yr else null
            }
            nextSemester = body.semester?.let { sem ->
                if (sem !in 1..8) throw ValidationException("semester", "Semester must be between 1 and 8")
                if (sem != user.semester) sem else null
            }
        }

        val newPhoto = body.profilePhotoBase64?.trim()?.takeIf { it.isNotEmpty() }?.let { raw ->
            validatePhotoPayload(raw)
        }
        val removePhoto = newPhoto == null && body.removeProfilePhoto && user.profilePhotoUpdatedAt != null

        return SanitizedChanges(
            fullName = nextFullName,
            username = nextUsername,
            fatherName = nextFatherName,
            branch = nextBranch,
            section = nextSection,
            rollNo = nextRollNo,
            employeeId = nextEmployeeId,
            year = nextYear,
            semester = nextSemester,
            newPhoto = newPhoto,
            removePhoto = removePhoto
        )
    }

    private fun validatePhotoPayload(rawBase64: String): ValidatedPhoto {
        val cleaned = rawBase64.substringAfter("base64,", rawBase64).replace("\\s+".toRegex(), "")
        val bytes = try {
            Base64.getDecoder().decode(cleaned)
        } catch (_: IllegalArgumentException) {
            throw ValidationException("profilePhoto", "Invalid profile photo encoding")
        }
        if (bytes.size < 16) {
            throw ValidationException("profilePhoto", "Profile photo is empty or corrupt")
        }
        if (bytes.size > maxPhotoBytes) {
            throw ValidationException("profilePhoto", "Profile photo must be 2 MB or smaller")
        }
        val detectedType = detectSafeImageType(bytes)
            ?: throw ValidationException("profilePhoto", "Only JPG, PNG, or WEBP images are supported")
        return ValidatedPhoto(bytes = bytes, contentType = detectedType)
    }

    private fun detectSafeImageType(bytes: ByteArray): String? {
        if (bytes.size >= 3 &&
            bytes[0] == 0xFF.toByte() &&
            bytes[1] == 0xD8.toByte() &&
            bytes[2] == 0xFF.toByte()
        ) {
            return MediaType.IMAGE_JPEG_VALUE
        }
        if (bytes.size >= 8 &&
            bytes[0] == 0x89.toByte() &&
            bytes[1] == 0x50.toByte() &&
            bytes[2] == 0x4E.toByte() &&
            bytes[3] == 0x47.toByte() &&
            bytes[4] == 0x0D.toByte() &&
            bytes[5] == 0x0A.toByte() &&
            bytes[6] == 0x1A.toByte() &&
            bytes[7] == 0x0A.toByte()
        ) {
            return MediaType.IMAGE_PNG_VALUE
        }
        if (bytes.size >= 12 &&
            bytes[0] == 'R'.code.toByte() &&
            bytes[1] == 'I'.code.toByte() &&
            bytes[2] == 'F'.code.toByte() &&
            bytes[3] == 'F'.code.toByte() &&
            bytes[8] == 'W'.code.toByte() &&
            bytes[9] == 'E'.code.toByte() &&
            bytes[10] == 'B'.code.toByte() &&
            bytes[11] == 'P'.code.toByte()
        ) {
            return "image/webp"
        }
        return null
    }

    private fun upsertPhoto(
        photoType: FacePhotoType,
        referenceId: UUID,
        contentType: String,
        bytes: ByteArray,
        now: Instant = Instant.now()
    ) {
        val existing = facePhotoRepository.findByPhotoTypeAndReferenceId(photoType, referenceId)
        if (existing != null) {
            existing.contentType = contentType
            existing.imageBytes = bytes
            existing.updatedAt = now
            facePhotoRepository.save(existing)
        } else {
            facePhotoRepository.save(
                FacePhoto(
                    photoType = photoType,
                    referenceId = referenceId,
                    contentType = contentType,
                    imageBytes = bytes,
                    createdAt = now,
                    updatedAt = now
                )
            )
        }
    }

    private fun applyChangesToUser(user: User, changes: SanitizedChanges) {
        val now = Instant.now()
        changes.fullName?.let { user.fullName = it }
        changes.username?.let { user.username = it }
        if (user.role != UserRole.FACULTY) {
            changes.fatherName?.let { user.fatherName = it }
        }
        if (user.role == UserRole.FACULTY) {
            changes.employeeId?.let { user.employeeId = it }
        }
        if (user.role == UserRole.FACULTY || user.role == UserRole.STUDENT) {
            changes.branch?.let { user.branch = it }
        }
        if (user.role == UserRole.STUDENT) {
            changes.section?.let { user.section = it }
            changes.rollNo?.let { user.rollNo = it }
            changes.year?.let { user.year = it }
            changes.semester?.let { user.semester = it }
        }
        val uid = user.id!!
        if (changes.newPhoto != null) {
            upsertPhoto(FacePhotoType.PROFILE, uid, changes.newPhoto.contentType, changes.newPhoto.bytes, now)
            user.profilePhotoUpdatedAt = now
        } else if (changes.removePhoto) {
            facePhotoRepository.deleteByPhotoTypeAndReferenceId(FacePhotoType.PROFILE, uid)
            user.profilePhotoUpdatedAt = null
        }
        user.updatedAt = now
    }

    private fun enrichResponses(requests: List<ProfileChangeRequest>): List<ProfileChangeItemResponse> {
        if (requests.isEmpty()) return emptyList()
        val userIds = requests.flatMap { listOfNotNull(it.userId, it.reviewedBy) }.distinct()
        val usersById = userRepository.findAllById(userIds).associateBy { it.id!! }
        return requests.mapNotNull { req ->
            val targetUser = usersById[req.userId] ?: return@mapNotNull null
            val reviewerName = req.reviewedBy?.let { usersById[it]?.fullName }
            req.toItemResponse(targetUser, reviewerName)
        }
    }

    private fun findUserOrThrow(userId: UUID): User =
        userRepository.findById(userId).orElseThrow { ResourceNotFoundException("User", userId.toString()) }

    private fun findRequestOrThrow(requestId: UUID): ProfileChangeRequest =
        profileChangeRequestRepository.findById(requestId)
            .orElseThrow { ResourceNotFoundException("Profile change request", requestId.toString()) }

    private fun User.toUserResponse() = UserResponse(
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
        profilePhotoVersion = profilePhotoUpdatedAt?.toEpochMilli(),
        createdAt = createdAt
    )

    private fun ProfileChangeRequest.toItemResponse(user: User, reviewerName: String? = null): ProfileChangeItemResponse {
        val diffs = buildList {
            fullName?.let { add(FieldDiff("fullName", "Full Name", user.fullName, it)) }
            username?.let { add(FieldDiff("username", "Username", user.username, it)) }
            if (targetRole != UserRole.FACULTY) {
                fatherName?.let { add(FieldDiff("fatherName", "Father's Name", user.fatherName, it)) }
            }
            if (targetRole == UserRole.FACULTY) {
                employeeId?.let { add(FieldDiff("employeeId", "Employee ID", user.employeeId, it)) }
            }
            branch?.let { add(FieldDiff("branch", if (targetRole == UserRole.FACULTY) "Department" else "Branch", user.branch, it)) }
            section?.let { add(FieldDiff("section", "Section", user.section, it)) }
            rollNo?.let { add(FieldDiff("rollNo", "Roll No", user.rollNo, it)) }
            year?.let { add(FieldDiff("year", "Year", user.year?.let { y -> "Year $y" }, "Year $it")) }
            semester?.let { add(FieldDiff("semester", "Semester", user.semester?.toString(), it.toString())) }
            if (hasPhotoChange) {
                add(
                    FieldDiff(
                        "profilePhoto",
                        "Profile Photo",
                        if (user.profilePhotoUpdatedAt != null) "Current photo" else "Initials",
                        "New photo"
                    )
                )
            } else if (removePhoto) {
                add(FieldDiff("profilePhoto", "Profile Photo", "Current photo", "Removed"))
            }
        }
        return ProfileChangeItemResponse(
            id = id!!,
            userId = userId,
            userEmail = user.email,
            userFullName = user.fullName,
            userUsername = user.username,
            userPhotoVersion = user.profilePhotoUpdatedAt?.toEpochMilli(),
            targetRole = targetRole,
            status = status,
            fullName = fullName,
            username = username,
            fatherName = fatherName,
            branch = branch,
            section = section,
            rollNo = rollNo,
            employeeId = employeeId,
            year = year,
            semester = semester,
            hasPhotoChange = hasPhotoChange,
            removePhoto = removePhoto,
            changes = diffs,
            reviewedBy = reviewedBy,
            reviewedByName = reviewerName,
            reviewedAt = reviewedAt,
            reviewNote = reviewNote,
            createdAt = createdAt
        )
    }
}

// ---- Controllers ----

@RestController
@RequestMapping("/api/profile")
class ProfileController(
    private val profileService: ProfileService
) {
    private fun currentUserId(): UUID =
        UUID.fromString(SecurityContextHolder.getContext().authentication.principal as String)

    private fun hasRole(role: String): Boolean =
        SecurityContextHolder.getContext().authentication.authorities.any { it.authority == "ROLE_$role" }

    @GetMapping("/me")
    fun getMyProfile(): MyProfileResponse = profileService.getMyProfile(currentUserId())

    @PutMapping("/me")
    fun updateMyProfile(@RequestBody request: UpdateMyProfileRequest): MyProfileResponse =
        profileService.submitOrApplyProfileUpdate(currentUserId(), request)

    @DeleteMapping("/pending")
    fun cancelMyPending(): MyProfileResponse =
        profileService.cancelMyPendingRequest(currentUserId())

    @GetMapping("/photo/{userId}")
    fun getProfilePhoto(@PathVariable userId: UUID): ResponseEntity<ByteArray> {
        val photo = profileService.getProfilePhoto(userId) ?: return ResponseEntity.notFound().build()
        return photoResponse(photo, cachePrivate = true)
    }

    @GetMapping("/pending-photo/{requestId}")
    fun getPendingProfilePhoto(@PathVariable requestId: UUID): ResponseEntity<ByteArray> {
        val photo = profileService.getPendingProfilePhoto(
            requestId = requestId,
            requesterId = currentUserId(),
            isAdmin = hasRole("ADMIN"),
            isFaculty = hasRole("FACULTY")
        ) ?: return ResponseEntity.notFound().build()
        return photoResponse(photo, cachePrivate = false)
    }

    private fun photoResponse(photo: FacePhoto, cachePrivate: Boolean): ResponseEntity<ByteArray> {
        val mediaType = try {
            MediaType.parseMediaType(photo.contentType)
        } catch (_: Exception) {
            MediaType.IMAGE_JPEG
        }
        val cache = if (cachePrivate) {
            CacheControl.maxAge(5, TimeUnit.MINUTES).cachePrivate()
        } else {
            CacheControl.noStore()
        }
        return ResponseEntity.ok()
            .contentType(mediaType)
            .cacheControl(cache)
            .body(photo.imageBytes)
    }
}

@RestController
@RequestMapping("/api/admin/profile-changes")
class AdminProfileChangeController(
    private val profileService: ProfileService
) {
    private fun currentUserId(): UUID =
        UUID.fromString(SecurityContextHolder.getContext().authentication.principal as String)

    @GetMapping
    fun listPending(): List<ProfileChangeItemResponse> = profileService.listForAdmin()

    @PostMapping("/{requestId}/approve")
    fun approve(
        @PathVariable requestId: UUID,
        @RequestBody(required = false) body: ReviewProfileChangeBody?
    ): ProfileChangeItemResponse =
        profileService.reviewByAdmin(requestId, currentUserId(), approve = true, note = body?.reviewNote)

    @PostMapping("/{requestId}/reject")
    fun reject(
        @PathVariable requestId: UUID,
        @RequestBody(required = false) body: ReviewProfileChangeBody?
    ): ProfileChangeItemResponse =
        profileService.reviewByAdmin(requestId, currentUserId(), approve = false, note = body?.reviewNote)
}

@RestController
@RequestMapping("/api/faculty/profile-changes")
class FacultyProfileChangeController(
    private val profileService: ProfileService
) {
    private fun currentUserId(): UUID =
        UUID.fromString(SecurityContextHolder.getContext().authentication.principal as String)

    private fun isCurrentAdmin(): Boolean =
        SecurityContextHolder.getContext().authentication.authorities.any { it.authority == "ROLE_ADMIN" }

    @GetMapping
    fun listPending(): List<ProfileChangeItemResponse> =
        profileService.listForFaculty(currentUserId(), isCurrentAdmin())

    @PostMapping("/{requestId}/approve")
    fun approve(
        @PathVariable requestId: UUID,
        @RequestBody(required = false) body: ReviewProfileChangeBody?
    ): ProfileChangeItemResponse =
        profileService.reviewByFaculty(requestId, currentUserId(), isCurrentAdmin(), approve = true, note = body?.reviewNote)

    @PostMapping("/{requestId}/reject")
    fun reject(
        @PathVariable requestId: UUID,
        @RequestBody(required = false) body: ReviewProfileChangeBody?
    ): ProfileChangeItemResponse =
        profileService.reviewByFaculty(requestId, currentUserId(), isCurrentAdmin(), approve = false, note = body?.reviewNote)
}
