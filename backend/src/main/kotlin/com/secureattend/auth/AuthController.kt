package com.secureattend.auth

import com.secureattend.common.entity.User
import com.secureattend.common.entity.UserRole
import com.secureattend.common.entity.UserStatus
import com.secureattend.common.exception.AccountDeactivatedException
import com.secureattend.common.exception.AccountPendingException
import com.secureattend.common.exception.InvalidCredentialsException
import com.secureattend.common.exception.ResourceAlreadyExistsException
import com.secureattend.common.exception.ResourceNotFoundException
import com.secureattend.common.repository.UserRepository
import com.secureattend.config.SecureAttendProperties
import jakarta.validation.Valid
import jakarta.validation.constraints.Email
import jakarta.validation.constraints.NotBlank
import jakarta.validation.constraints.Size
import org.slf4j.LoggerFactory
import org.springframework.http.HttpStatus
import org.springframework.security.core.context.SecurityContextHolder
import org.springframework.security.crypto.password.PasswordEncoder
import org.springframework.web.bind.annotation.*
import java.time.Instant
import java.util.UUID

// ---- DTOs ----

data class RegisterRequest(
    @field:Email @field:NotBlank val email: String,
    @field:NotBlank @field:Size(min = 3, max = 30) val username: String,
    @field:NotBlank @field:Size(min = 8) val password: String,
    @field:NotBlank val fullName: String,
    val role: UserRole = UserRole.STUDENT,
    val branch: String? = null,
    val section: String? = null,
    val rollNo: String? = null,
    val fatherName: String? = null,
    val employeeId: String? = null,
    val year: Int? = null,
    val semester: Int? = null
)

data class LoginRequest(
    @field:NotBlank val email: String, // Accepts email OR username
    @field:NotBlank val password: String
)

data class RefreshRequest(
    @field:NotBlank val refreshToken: String
)

data class ChangePasswordRequest(
    @field:NotBlank val currentPassword: String,
    @field:NotBlank @field:Size(min = 8) val newPassword: String
)

data class UserResponse(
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
    val profilePhotoVersion: Long? = null,
    val createdAt: Instant
)

data class LoginResponse(
    val accessToken: String,
    val refreshToken: String,
    val tokenType: String = "Bearer",
    val expiresIn: Long,
    val user: UserResponse
)

data class RefreshResponse(
    val accessToken: String,
    val expiresIn: Long
)

// ---- Controller ----

@RestController
@RequestMapping("/api/auth")
class AuthController(
    private val userRepository: UserRepository,
    private val passwordEncoder: PasswordEncoder,
    private val jwtService: JwtService,
    private val props: SecureAttendProperties
) {
    private val log = LoggerFactory.getLogger(javaClass)
    private val employeeIdRegex = Regex("^[A-Za-z0-9][A-Za-z0-9._/-]{1,49}$")

    @PostMapping("/register")
    @ResponseStatus(HttpStatus.CREATED)
    fun register(@Valid @RequestBody request: RegisterRequest): UserResponse {
        val normalizedEmail = request.email.trim().lowercase()
        val normalizedUsername = request.username.trim().lowercase()

        val allowedDomains = props.auth.domainList()
        if (allowedDomains.isNotEmpty() && allowedDomains.none { normalizedEmail.endsWith(it) }) {
            throw com.secureattend.common.exception.ValidationException(
                "email",
                "Email must end with ${allowedDomains.joinToString(" or ")}"
            )
        }

        if (userRepository.existsByEmail(normalizedEmail)) {
            throw ResourceAlreadyExistsException("User", normalizedEmail)
        }

        if (!normalizedUsername.matches(Regex("^[a-zA-Z0-9_]{3,30}$"))) {
            throw com.secureattend.common.exception.ValidationException(
                "username",
                "Username must be 3-30 characters long and contain only letters, numbers, and underscores"
            )
        }
        if (userRepository.existsByUsername(normalizedUsername)) {
            throw ResourceAlreadyExistsException("Username", normalizedUsername)
        }

        if (request.role == UserRole.ADMIN) {
            throw com.secureattend.common.exception.ValidationException("role", "Admin accounts cannot be self-registered")
        }

        if (request.branch.isNullOrBlank()) {
            throw com.secureattend.common.exception.ValidationException("branch", "Branch is required")
        }
        val normalizedEmployeeId: String?
        val normalizedFatherName: String?
        val normalizedSection: String?
        val normalizedRollNo: String?
        val normalizedYear: Int?
        val normalizedSemester: Int?

        if (request.role == UserRole.STUDENT) {
            if (request.fatherName.isNullOrBlank()) {
                throw com.secureattend.common.exception.ValidationException("fatherName", "Father's name is required")
            }
            if (request.section.isNullOrBlank()) {
                throw com.secureattend.common.exception.ValidationException("section", "Section is required for students")
            }
            if (request.rollNo.isNullOrBlank()) {
                throw com.secureattend.common.exception.ValidationException("rollNo", "Roll number is required for students")
            }
            if (!request.rollNo.trim().matches(Regex("^[0-9]+$"))) {
                throw com.secureattend.common.exception.ValidationException("rollNo", "Roll number must be numerical only")
            }
            if (request.year == null || request.year !in 1..4) {
                throw com.secureattend.common.exception.ValidationException("year", "Year must be between 1 and 4 for students")
            }
            if (request.semester == null || request.semester !in 1..8) {
                throw com.secureattend.common.exception.ValidationException("semester", "Semester must be between 1 and 8 for students")
            }
            normalizedEmployeeId = null
            normalizedFatherName = request.fatherName.trim()
            normalizedSection = request.section.trim()
            normalizedRollNo = request.rollNo.trim()
            normalizedYear = request.year
            normalizedSemester = request.semester
        } else {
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
            normalizedEmployeeId = empId
            normalizedFatherName = null
            normalizedSection = null
            normalizedRollNo = null
            normalizedYear = null
            normalizedSemester = null
        }

        val user = userRepository.save(
            User(
                email = normalizedEmail,
                username = normalizedUsername,
                passwordHash = passwordEncoder.encode(request.password),
                fullName = request.fullName.trim(),
                role = request.role,
                branch = request.branch.trim(),
                section = normalizedSection,
                rollNo = normalizedRollNo,
                fatherName = normalizedFatherName,
                employeeId = normalizedEmployeeId,
                year = normalizedYear,
                semester = normalizedSemester
            )
        )

        log.info("User registered: {} (username: {}) with role {}", user.email, user.username, user.role)
        return user.toResponse()
    }

    @PostMapping("/login")
    fun login(@Valid @RequestBody request: LoginRequest): LoginResponse {
        val identifier = request.email.trim().lowercase()
        val user = (if (identifier.contains("@")) {
            userRepository.findByEmail(identifier)
        } else {
            userRepository.findByUsername(identifier)
        }) ?: userRepository.findByEmail(identifier)
            ?: userRepository.findByUsername(identifier)
            ?: throw InvalidCredentialsException()

        if (!passwordEncoder.matches(request.password, user.passwordHash)) {
            throw InvalidCredentialsException()
        }

        if (user.status == UserStatus.DEACTIVATED) {
            throw AccountDeactivatedException()
        }
        if (user.status == UserStatus.PENDING) {
            throw AccountPendingException()
        }

        val accessToken = jwtService.generateAccessToken(user.id!!, user.email, user.role)
        val refreshToken = jwtService.generateRefreshToken(user.id)

        log.info("User logged in: {} ({})", user.email, user.role)
        return LoginResponse(
            accessToken = accessToken,
            refreshToken = refreshToken,
            expiresIn = props.jwt.accessTokenExpiryMinutes * 60,
            user = user.toResponse()
        )
    }

    @PostMapping("/refresh")
    fun refresh(@Valid @RequestBody request: RefreshRequest): RefreshResponse {
        val claims = jwtService.validateToken(request.refreshToken)
            ?: throw InvalidCredentialsException()

        if (!jwtService.isRefreshToken(claims)) {
            throw InvalidCredentialsException()
        }

        val userId = try { UUID.fromString(claims.subject) } catch (_: Exception) {
            throw InvalidCredentialsException()
        }
        val user = userRepository.findById(userId)
            .orElseThrow { ResourceNotFoundException("User", userId.toString()) }

        if (user.status == UserStatus.DEACTIVATED) {
            throw AccountDeactivatedException()
        }
        if (user.status == UserStatus.PENDING) {
            throw AccountPendingException()
        }

        val newAccessToken = jwtService.generateAccessToken(user.id!!, user.email, user.role)

        return RefreshResponse(
            accessToken = newAccessToken,
            expiresIn = props.jwt.accessTokenExpiryMinutes * 60
        )
    }

    @GetMapping("/me")
    fun getCurrentUser(): UserResponse {
        val authentication = SecurityContextHolder.getContext().authentication
            ?: throw InvalidCredentialsException()
        val principal = authentication.principal as? String
            ?: throw InvalidCredentialsException()
        val userId = try {
            UUID.fromString(principal)
        } catch (_: Exception) {
            throw InvalidCredentialsException()
        }
        val user = userRepository.findById(userId)
            .orElseThrow { ResourceNotFoundException("User", userId.toString()) }
        return user.toResponse()
    }

    @PostMapping("/change-password")
    fun changePassword(@Valid @RequestBody request: ChangePasswordRequest): Map<String, String> {
        val principal = SecurityContextHolder.getContext().authentication?.principal as? String
            ?: throw InvalidCredentialsException()
        val userId = try {
            UUID.fromString(principal)
        } catch (_: Exception) {
            throw InvalidCredentialsException()
        }
        val user = userRepository.findById(userId)
            .orElseThrow { ResourceNotFoundException("User", userId.toString()) }
        if (!passwordEncoder.matches(request.currentPassword, user.passwordHash)) {
            throw InvalidCredentialsException()
        }
        user.passwordHash = passwordEncoder.encode(request.newPassword)
        user.updatedAt = Instant.now()
        userRepository.save(user)
        return mapOf("message" to "Password changed successfully")
    }

    private fun User.toResponse() = UserResponse(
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
}
