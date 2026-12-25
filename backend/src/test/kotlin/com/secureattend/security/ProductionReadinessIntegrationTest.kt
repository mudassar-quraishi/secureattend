package com.secureattend.security

import com.secureattend.auth.JwtService
import com.secureattend.common.entity.AnomalyScanFeature
import com.secureattend.common.entity.Course
import com.secureattend.common.entity.CourseEnrollment
import com.secureattend.common.entity.CourseEnrollmentId
import com.secureattend.common.entity.DeviceRegistration
import com.secureattend.common.entity.FaceEmbedding
import com.secureattend.common.entity.FacePhoto
import com.secureattend.common.entity.FacePhotoType
import com.secureattend.common.entity.PasswordResetToken
import com.secureattend.common.entity.ReviewDecision
import com.secureattend.common.entity.ReviewQueueEntry
import com.secureattend.common.entity.Scan
import com.secureattend.common.entity.ScanLayerResult
import com.secureattend.common.entity.ScanStatus
import com.secureattend.common.entity.Session
import com.secureattend.common.entity.SessionStatus
import com.secureattend.common.entity.User
import com.secureattend.common.entity.UserRole
import com.secureattend.common.entity.UserStatus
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
import com.secureattend.config.*
import com.secureattend.session.QrTokenService
import com.fasterxml.jackson.databind.ObjectMapper
import org.junit.jupiter.api.Assertions.assertDoesNotThrow
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.http.MediaType
import org.springframework.mock.web.MockMultipartFile
import org.springframework.security.crypto.password.PasswordEncoder
import org.springframework.test.context.TestPropertySource
import org.springframework.test.web.servlet.MockMvc
import org.springframework.test.web.servlet.delete
import org.springframework.test.web.servlet.get
import org.springframework.test.web.servlet.multipart
import org.springframework.test.web.servlet.patch
import org.springframework.test.web.servlet.post
import org.springframework.test.web.servlet.put
import java.util.UUID

@SpringBootTest
@AutoConfigureMockMvc
@TestPropertySource(
    properties = [
        "spring.datasource.url=jdbc:h2:mem:sec_test_db;MODE=PostgreSQL;DATABASE_TO_LOWER=TRUE;DB_CLOSE_DELAY=-1",
        "spring.datasource.username=sa",
        "spring.datasource.password=",
        "spring.datasource.driver-class-name=org.h2.Driver",
        "spring.flyway.enabled=false",
        "spring.h2.console.enabled=false",
        "spring.jpa.hibernate.ddl-auto=create-drop",
        "secureattend.bootstrap.seed-sample-data=false",
        "secureattend.admin.bootstrap-email=",
        "secureattend.admin.bootstrap-password="
    ]
)
class ProductionReadinessIntegrationTest {

    @Autowired
    private lateinit var mockMvc: MockMvc

    @Autowired
    private lateinit var userRepository: UserRepository

    @Autowired
    private lateinit var passwordEncoder: PasswordEncoder

    @Autowired
    private lateinit var jwtService: JwtService

    @Autowired
    private lateinit var courseRepository: CourseRepository

    @Autowired
    private lateinit var courseEnrollmentRepository: CourseEnrollmentRepository

    @Autowired
    private lateinit var deviceRegistrationRepository: DeviceRegistrationRepository

    @Autowired
    private lateinit var profileChangeRequestRepository: ProfileChangeRequestRepository

    @Autowired
    private lateinit var sessionRepository: SessionRepository

    @Autowired
    private lateinit var scanRepository: ScanRepository

    @Autowired
    private lateinit var scanLayerResultRepository: ScanLayerResultRepository

    @Autowired
    private lateinit var reviewQueueRepository: ReviewQueueRepository

    @Autowired
    private lateinit var anomalyScanFeatureRepository: AnomalyScanFeatureRepository

    @Autowired
    private lateinit var facePhotoRepository: FacePhotoRepository

    @Autowired
    private lateinit var faceEmbeddingRepository: FaceEmbeddingRepository

    @Autowired
    private lateinit var passwordResetTokenRepository: PasswordResetTokenRepository

    @Autowired
    private lateinit var qrTokenService: QrTokenService

    @Test
    fun `actuator health endpoint is publicly reachable`() {
        mockMvc.get("/actuator/health")
            .andExpect {
                status { isOk() }
            }
    }

    @Test
    fun `h2 console route is blocked when disabled`() {
        mockMvc.get("/h2-console")
            .andExpect {
                status { is4xxClientError() }
            }
    }

    @Test
    fun `student cannot access another student enrolled face photo or self-replace device`() {
        val student = userRepository.save(
            User(
                email = "stu_${UUID.randomUUID().toString().take(8)}@kiet.edu",
                username = "stu_${UUID.randomUUID().toString().take(8)}",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Student User",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE
            )
        )
        val token = jwtService.generateAccessToken(student.id!!, student.email, student.role)

        mockMvc.get("/api/enrollment/student/${UUID.randomUUID()}/face-image") {
            header("Authorization", "Bearer $token")
        }.andExpect {
            status { isForbidden() }
        }

        mockMvc.get("/api/scan/${UUID.randomUUID()}/face-image") {
            header("Authorization", "Bearer $token")
        }.andExpect {
            status { isForbidden() }
        }

        mockMvc.put("/api/enrollment/device") {
            header("Authorization", "Bearer $token")
            contentType = MediaType.APPLICATION_JSON
            content = """{"fingerprintHash":"abc123"}"""
        }.andExpect {
            status { isForbidden() }
        }
    }

    @Test
    fun `deactivated user refresh token is rejected`() {
        val deactivated = userRepository.save(
            User(
                email = "deact_${UUID.randomUUID().toString().take(8)}@kiet.edu",
                username = "deact_${UUID.randomUUID().toString().take(8)}",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Deactivated Student",
                role = UserRole.STUDENT,
                status = UserStatus.DEACTIVATED
            )
        )
        val refreshToken = jwtService.generateRefreshToken(deactivated.id!!)

        mockMvc.post("/api/auth/refresh") {
            contentType = MediaType.APPLICATION_JSON
            content = """{"refreshToken":"$refreshToken"}"""
        }.andExpect {
            status { isForbidden() }
        }
    }

    @Test
    fun `production config validator rejects dev default secrets and passes valid secrets`() {
        val invalidValidator = ProductionConfigValidator(SecureAttendProperties())
        assertThrows(IllegalArgumentException::class.java) {
            invalidValidator.validate()
        }

        val validProps = SecureAttendProperties(
            jwt = JwtProperties(secret = "prod-jwt-signing-secret-over-32-characters-long-123"),
            qr = QrProperties(hmacSecret = "prod-qr-hmac-secret-completely-different-over-32-chars"),
            mlService = MlServiceProperties(apiKey = "prod-internal-ml-key-32-chars-minimum"),
            admin = AdminProperties(bootstrapEmail = "admin@kiet.edu", bootstrapPassword = "VeryStrongAdminPassword!99"),
            bootstrap = BootstrapProperties(seedSampleData = false)
        )
        assertDoesNotThrow {
            ProductionConfigValidator(validProps).validate()
        }
    }

    @Test
    fun `admin can filter courses and users with nullable or search parameters`() {
        val admin = userRepository.save(
            User(
                email = "adm_${UUID.randomUUID().toString().take(8)}@kiet.edu",
                username = "adm_${UUID.randomUUID().toString().take(8)}",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Admin Checker",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val token = jwtService.generateAccessToken(admin.id!!, admin.email, admin.role)

        mockMvc.get("/api/admin/courses?page=0&size=50") {
            header("Authorization", "Bearer $token")
        }.andExpect {
            status { isOk() }
        }

        mockMvc.get("/api/admin/courses?search=ada&branch=CSE&isActive=true") {
            header("Authorization", "Bearer $token")
        }.andExpect {
            status { isOk() }
        }

        mockMvc.get("/api/admin/users?page=0&size=100") {
            header("Authorization", "Bearer $token")
        }.andExpect {
            status { isOk() }
        }

        mockMvc.get("/api/admin/users?status=ACTIVE&search=admin") {
            header("Authorization", "Bearer $token")
        }.andExpect {
            status { isOk() }
        }

        mockMvc.get("/api/admin/users?role=STUDENT&year=2&semester=3") {
            header("Authorization", "Bearer $token")
        }.andExpect {
            status { isOk() }
        }
    }

    @Test
    fun `admin can download sample excel templates, import students and faculty, and query stats`() {
        val admin = userRepository.save(
            User(
                email = "excel_${UUID.randomUUID().toString().take(8)}@kiet.edu",
                username = "excel_${UUID.randomUUID().toString().take(8)}",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Excel Admin",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val token = jwtService.generateAccessToken(admin.id!!, admin.email, admin.role)

        val studentTemplateBytes = mockMvc.get("/api/admin/users/import-template?role=STUDENT") {
            header("Authorization", "Bearer $token")
        }.andExpect {
            status { isOk() }
        }.andReturn().response.contentAsByteArray

        val facultyTemplateBytes = mockMvc.get("/api/admin/users/import-template?role=FACULTY") {
            header("Authorization", "Bearer $token")
        }.andExpect {
            status { isOk() }
        }.andReturn().response.contentAsByteArray

        val studentFile = MockMultipartFile(
            "file",
            "students.xlsx",
            "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            studentTemplateBytes
        )
        mockMvc.multipart("/api/admin/users/import?role=STUDENT") {
            file(studentFile)
            header("Authorization", "Bearer $token")
        }.andExpect {
            status { isOk() }
            jsonPath("$.createdCount") { value(2) }
            jsonPath("$.skippedCount") { value(0) }
        }

        val facultyFile = MockMultipartFile(
            "file",
            "faculty.xlsx",
            "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            facultyTemplateBytes
        )
        mockMvc.multipart("/api/admin/users/import?role=FACULTY") {
            file(facultyFile)
            header("Authorization", "Bearer $token")
        }.andExpect {
            status { isOk() }
            jsonPath("$.createdCount") { value(2) }
            jsonPath("$.skippedCount") { value(0) }
        }

        mockMvc.get("/api/admin/stats") {
            header("Authorization", "Bearer $token")
        }.andExpect {
            status { isOk() }
            jsonPath("$.weeklyTrend.length()") { value(7) }
        }

        mockMvc.get("/api/admin/reports/shortages?threshold=75") {
            header("Authorization", "Bearer $token")
        }.andExpect {
            status { isOk() }
        }
    }

    @Test
    fun `faculty can inspect assigned students and unbind their devices while unassigned students are forbidden`() {
        val admin = userRepository.save(
            User(
                email = "fac_adm_${UUID.randomUUID().toString().take(8)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Admin Seed",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val faculty = userRepository.save(
            User(
                email = "fac_${UUID.randomUUID().toString().take(8)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Prof. Scoping",
                role = UserRole.FACULTY,
                status = UserStatus.ACTIVE,
                branch = "CSE"
            )
        )
        val assignedStudent = userRepository.save(
            User(
                email = "ast_${UUID.randomUUID().toString().take(8)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Assigned Student",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = "CSE",
                section = "A",
                rollNo = "2200290100101",
                semester = 6
            )
        )
        val otherStudent = userRepository.save(
            User(
                email = "ost_${UUID.randomUUID().toString().take(8)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Other Student",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = "IT"
            )
        )

        val course = courseRepository.save(
            Course(
                code = "CS-${UUID.randomUUID().toString().take(4).uppercase()}",
                name = "Assigned Subject",
                branch = "CSE",
                year = 3,
                semester = 6,
                facultyId = faculty.id,
                createdBy = admin.id!!
            )
        )
        courseEnrollmentRepository.save(
            CourseEnrollment(id = CourseEnrollmentId(studentId = assignedStudent.id!!, courseId = course.id!!))
        )
        deviceRegistrationRepository.save(
            DeviceRegistration(
                studentId = assignedStudent.id!!,
                fingerprintHash = "abcdef1234567890abcdef1234567890",
                deviceInfo = """{"platform":"android","brand":"samsung","model":"SM-S918B","version":"14"}""",
                isActive = true
            )
        )

        val facultyToken = jwtService.generateAccessToken(faculty.id!!, faculty.email, faculty.role)
        val studentToken = jwtService.generateAccessToken(assignedStudent.id!!, assignedStudent.email, assignedStudent.role)

        mockMvc.get("/api/faculty/students") {
            header("Authorization", "Bearer $studentToken")
        }.andExpect {
            status { isForbidden() }
        }

        mockMvc.get("/api/faculty/students") {
            header("Authorization", "Bearer $facultyToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$[0].fullName") { value("Assigned Student") }
            jsonPath("$[0].deviceRegistered") { value(true) }
            jsonPath("$[0].activeDevice.platform") { value("android") }
            jsonPath("$[0].assignedCourses[0].courseCode") { value(course.code) }
        }

        mockMvc.get("/api/faculty/students/${otherStudent.id}") {
            header("Authorization", "Bearer $facultyToken")
        }.andExpect {
            status { isForbidden() }
        }

        mockMvc.delete("/api/faculty/students/${assignedStudent.id}/device") {
            header("Authorization", "Bearer $facultyToken")
        }.andExpect {
            status { isOk() }
        }

        mockMvc.get("/api/faculty/students/${assignedStudent.id}") {
            header("Authorization", "Bearer $facultyToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.deviceRegistered") { value(false) }
            jsonPath("$.devices[0].isActive") { value(false) }
        }
    }

    @Test
    fun `profile update approval workflow enforces role permissions across admin, faculty, and student`() {
        val admin = userRepository.save(
            User(
                email = "adm_p_${UUID.randomUUID().toString().take(8)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Admin Initial",
                fatherName = "Admin Father Old",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val assignedFaculty = userRepository.save(
            User(
                email = "fac_p_${UUID.randomUUID().toString().take(8)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Dr. Faculty Initial",
                fatherName = "Fac Father",
                role = UserRole.FACULTY,
                status = UserStatus.ACTIVE,
                branch = "CSE"
            )
        )
        val otherFaculty = userRepository.save(
            User(
                email = "ofac_p_${UUID.randomUUID().toString().take(8)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Unassigned Faculty",
                role = UserRole.FACULTY,
                status = UserStatus.ACTIVE,
                branch = "IT"
            )
        )
        val student = userRepository.save(
            User(
                email = "stu_p_${UUID.randomUUID().toString().take(8)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Student Initial",
                fatherName = "Old Father",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = "CSE",
                section = "A",
                rollNo = "2200290100099",
                semester = 5
            )
        )

        val course = courseRepository.save(
            Course(
                code = "PROF-${UUID.randomUUID().toString().take(4).uppercase()}",
                name = "Profile Test Course",
                branch = "CSE",
                year = 3,
                semester = 5,
                facultyId = assignedFaculty.id,
                createdBy = admin.id!!
            )
        )
        courseEnrollmentRepository.save(
            CourseEnrollment(id = CourseEnrollmentId(studentId = student.id!!, courseId = course.id!!))
        )

        val adminToken = jwtService.generateAccessToken(admin.id!!, admin.email, admin.role)
        val assignedFacultyToken = jwtService.generateAccessToken(assignedFaculty.id!!, assignedFaculty.email, assignedFaculty.role)
        val otherFacultyToken = jwtService.generateAccessToken(otherFaculty.id!!, otherFaculty.email, otherFaculty.role)
        val studentToken = jwtService.generateAccessToken(student.id!!, student.email, student.role)

        // 1. Admin changes take effect immediately
        mockMvc.put("/api/profile/me") {
            header("Authorization", "Bearer $adminToken")
            contentType = MediaType.APPLICATION_JSON
            content = """{"fullName":"Admin Updated","fatherName":"Admin Father New"}"""
        }.andExpect {
            status { isOk() }
            jsonPath("$.appliedImmediately") { value(true) }
            jsonPath("$.user.fullName") { value("Admin Updated") }
            jsonPath("$.user.fatherName") { value("Admin Father New") }
        }

        // 2. Faculty changes require Admin approval (Faculty cannot approve Faculty changes)
        mockMvc.put("/api/profile/me") {
            header("Authorization", "Bearer $assignedFacultyToken")
            contentType = MediaType.APPLICATION_JSON
            content = """{"fullName":"Dr. Faculty Updated","branch":"IT"}"""
        }.andExpect {
            status { isOk() }
            jsonPath("$.appliedImmediately") { value(false) }
            jsonPath("$.pendingRequest.status") { value("PENDING") }
            jsonPath("$.user.fullName") { value("Dr. Faculty Initial") }
        }

        val facultyReq = profileChangeRequestRepository.findFirstByUserIdAndStatusOrderByCreatedAtDesc(
            assignedFaculty.id!!,
            com.secureattend.common.entity.ProfileChangeStatus.PENDING
        )!!

        mockMvc.post("/api/faculty/profile-changes/${facultyReq.id}/approve") {
            header("Authorization", "Bearer $otherFacultyToken")
        }.andExpect {
            status { isForbidden() }
        }

        mockMvc.post("/api/admin/profile-changes/${facultyReq.id}/approve") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.status") { value("APPROVED") }
            jsonPath("$.fullName") { value("Dr. Faculty Updated") }
        }

        // 3. Student changes can be approved by assigned Faculty (not unassigned Faculty) or Admin
        mockMvc.put("/api/profile/me") {
            header("Authorization", "Bearer $studentToken")
            contentType = MediaType.APPLICATION_JSON
            content = """{"fullName":"Student Updated","fatherName":"New Father","section":"B","semester":6}"""
        }.andExpect {
            status { isOk() }
            jsonPath("$.appliedImmediately") { value(false) }
            jsonPath("$.pendingRequest.status") { value("PENDING") }
        }

        val studentReq = profileChangeRequestRepository.findFirstByUserIdAndStatusOrderByCreatedAtDesc(
            student.id!!,
            com.secureattend.common.entity.ProfileChangeStatus.PENDING
        )!!

        // Student cannot approve own request
        mockMvc.post("/api/faculty/profile-changes/${studentReq.id}/approve") {
            header("Authorization", "Bearer $studentToken")
        }.andExpect {
            status { isForbidden() }
        }

        // Unassigned faculty cannot see or approve this student's request
        mockMvc.post("/api/faculty/profile-changes/${studentReq.id}/approve") {
            header("Authorization", "Bearer $otherFacultyToken")
        }.andExpect {
            status { isForbidden() }
        }

        // Assigned faculty sees & approves
        mockMvc.get("/api/faculty/profile-changes") {
            header("Authorization", "Bearer $assignedFacultyToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$[0].id") { value(studentReq.id.toString()) }
        }

        mockMvc.post("/api/faculty/profile-changes/${studentReq.id}/approve") {
            header("Authorization", "Bearer $assignedFacultyToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.status") { value("APPROVED") }
        }

        mockMvc.get("/api/profile/me") {
            header("Authorization", "Bearer $studentToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.user.fullName") { value("Student Updated") }
            jsonPath("$.user.fatherName") { value("New Father") }
            jsonPath("$.user.section") { value("B") }
            jsonPath("$.user.semester") { value(6) }
            jsonPath("$.lastReviewedRequest.status") { value("APPROVED") }
        }

        // 4. Profile photos: Admin updates immediately; Faculty -> Admin approval; Student -> Faculty/Admin approval
        val validPngBytes = byteArrayOf(
            0x89.toByte(), 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
            0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
            0x00, 0x00, 0x00, 0x01
        )
        val validPngBase64 = java.util.Base64.getEncoder().encodeToString(validPngBytes)
        val invalidBase64 = java.util.Base64.getEncoder().encodeToString("<svg>bad</svg>".toByteArray())

        // Reject invalid non-raster payload
        mockMvc.put("/api/profile/me") {
            header("Authorization", "Bearer $adminToken")
            contentType = MediaType.APPLICATION_JSON
            content = """{"profilePhotoBase64":"$invalidBase64","profilePhotoContentType":"image/svg+xml"}"""
        }.andExpect {
            status { isBadRequest() }
        }

        // Admin photo applies immediately and is fetchable via GET /api/profile/photo/{userId}
        mockMvc.put("/api/profile/me") {
            header("Authorization", "Bearer $adminToken")
            contentType = MediaType.APPLICATION_JSON
            content = """{"profilePhotoBase64":"$validPngBase64","profilePhotoContentType":"image/png"}"""
        }.andExpect {
            status { isOk() }
            jsonPath("$.appliedImmediately") { value(true) }
            jsonPath("$.user.profilePhotoVersion") { isNumber() }
        }

        mockMvc.get("/api/profile/photo/${admin.id}") {
            header("Authorization", "Bearer $studentToken")
        }.andExpect {
            status { isOk() }
            content { contentType(MediaType.IMAGE_PNG) }
        }

        // Admin removes photo immediately -> photo endpoint returns 404
        mockMvc.put("/api/profile/me") {
            header("Authorization", "Bearer $adminToken")
            contentType = MediaType.APPLICATION_JSON
            content = """{"removeProfilePhoto":true}"""
        }.andExpect {
            status { isOk() }
            jsonPath("$.appliedImmediately") { value(true) }
            jsonPath("$.user.profilePhotoVersion") { doesNotExist() }
        }

        mockMvc.get("/api/profile/photo/${admin.id}") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isNotFound() }
        }

        // Faculty photo creates pending photo request; unassigned faculty gets 403 on pending photo; Admin approves -> live photo appears
        mockMvc.put("/api/profile/me") {
            header("Authorization", "Bearer $assignedFacultyToken")
            contentType = MediaType.APPLICATION_JSON
            content = """{"profilePhotoBase64":"$validPngBase64"}"""
        }.andExpect {
            status { isOk() }
            jsonPath("$.appliedImmediately") { value(false) }
            jsonPath("$.pendingRequest.hasPhotoChange") { value(true) }
        }

        val facPhotoReq = profileChangeRequestRepository.findFirstByUserIdAndStatusOrderByCreatedAtDesc(
            assignedFaculty.id!!,
            com.secureattend.common.entity.ProfileChangeStatus.PENDING
        )!!

        mockMvc.get("/api/profile/pending-photo/${facPhotoReq.id}") {
            header("Authorization", "Bearer $otherFacultyToken")
        }.andExpect {
            status { isForbidden() }
        }

        mockMvc.get("/api/profile/pending-photo/${facPhotoReq.id}") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isOk() }
            content { contentType(MediaType.IMAGE_PNG) }
        }

        mockMvc.post("/api/admin/profile-changes/${facPhotoReq.id}/approve") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.status") { value("APPROVED") }
        }

        mockMvc.get("/api/profile/photo/${assignedFaculty.id}") {
            header("Authorization", "Bearer $assignedFacultyToken")
        }.andExpect {
            status { isOk() }
            content { contentType(MediaType.IMAGE_PNG) }
        }

        // Student photo update -> unassigned faculty gets 403, assigned faculty approves -> student photo becomes active
        mockMvc.put("/api/profile/me") {
            header("Authorization", "Bearer $studentToken")
            contentType = MediaType.APPLICATION_JSON
            content = """{"profilePhotoBase64":"$validPngBase64"}"""
        }.andExpect {
            status { isOk() }
            jsonPath("$.pendingRequest.hasPhotoChange") { value(true) }
        }

        val stuPhotoReq = profileChangeRequestRepository.findFirstByUserIdAndStatusOrderByCreatedAtDesc(
            student.id!!,
            com.secureattend.common.entity.ProfileChangeStatus.PENDING
        )!!

        mockMvc.get("/api/profile/pending-photo/${stuPhotoReq.id}") {
            header("Authorization", "Bearer $otherFacultyToken")
        }.andExpect {
            status { isForbidden() }
        }

        mockMvc.post("/api/faculty/profile-changes/${stuPhotoReq.id}/approve") {
            header("Authorization", "Bearer $assignedFacultyToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.status") { value("APPROVED") }
        }

        mockMvc.get("/api/profile/photo/${student.id}") {
            header("Authorization", "Bearer $studentToken")
        }.andExpect {
            status { isOk() }
            content { contentType(MediaType.IMAGE_PNG) }
        }
    }

    @Test
    fun `faculty registration and profile updates use employeeId without fatherName or rollNo`() {
        val admin = userRepository.save(
            User(
                email = "adm_emp_${UUID.randomUUID().toString().take(8)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Admin Emp",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val adminToken = jwtService.generateAccessToken(admin.id!!, admin.email, admin.role)

        val suffix = UUID.randomUUID().toString().take(6)
        val empId = "EMP-$suffix"
        val facEmail = "fac_$suffix@kiet.edu"
        val facUser = "fac_$suffix"

        // Missing employeeId fails for faculty
        mockMvc.post("/api/auth/register") {
            contentType = MediaType.APPLICATION_JSON
            content = """{"email":"miss_$facEmail","username":"miss_$facUser","password":"Password123!","fullName":"No Emp Faculty","role":"FACULTY","branch":"MCA"}"""
        }.andExpect {
            status { isBadRequest() }
        }

        // Valid faculty registration succeeds WITHOUT rollNo or fatherName, and ignores stray rollNo/fatherName
        mockMvc.post("/api/auth/register") {
            contentType = MediaType.APPLICATION_JSON
            content = """{"email":"$facEmail","username":"$facUser","password":"Password123!","fullName":"Saurabh Chaudhary","role":"FACULTY","branch":"MCA","employeeId":"$empId","rollNo":"123456","fatherName":"Should Be Ignored","year":2}"""
        }.andExpect {
            status { isCreated() }
            jsonPath("$.role") { value("FACULTY") }
            jsonPath("$.employeeId") { value(empId) }
            jsonPath("$.rollNo") { doesNotExist() }
            jsonPath("$.fatherName") { doesNotExist() }
            jsonPath("$.year") { doesNotExist() }
            jsonPath("$.semester") { doesNotExist() }
            jsonPath("$.section") { doesNotExist() }
        }

        // Duplicate employeeId (case-insensitive) is rejected
        mockMvc.post("/api/auth/register") {
            contentType = MediaType.APPLICATION_JSON
            content = """{"email":"dup_$facEmail","username":"dup_$facUser","password":"Password123!","fullName":"Dup Faculty","role":"FACULTY","branch":"CSE","employeeId":"${empId.lowercase()}"}"""
        }.andExpect {
            status { isConflict() }
        }

        // Student registration still requires fatherName & rollNo and clears stray employeeId
        val stuEmail = "stu_$suffix@kiet.edu"
        val stuUser = "stu_$suffix"
        mockMvc.post("/api/auth/register") {
            contentType = MediaType.APPLICATION_JSON
            content = """{"email":"$stuEmail","username":"$stuUser","password":"Password123!","fullName":"Student Test","role":"STUDENT","branch":"CSE","section":"A","year":3,"semester":6,"rollNo":"2200290100777","employeeId":"EMP-IGNORED"}"""
        }.andExpect {
            status { isBadRequest() }
        }

        // Invalid year rejected for students
        mockMvc.post("/api/auth/register") {
            contentType = MediaType.APPLICATION_JSON
            content = """{"email":"yr_$stuEmail","username":"yr_$stuUser","password":"Password123!","fullName":"Student Test","role":"STUDENT","branch":"CSE","section":"A","year":5,"semester":6,"rollNo":"2200290100778","fatherName":"Father Name"}"""
        }.andExpect {
            status { isBadRequest() }
        }

        mockMvc.post("/api/auth/register") {
            contentType = MediaType.APPLICATION_JSON
            content = """{"email":"$stuEmail","username":"$stuUser","password":"Password123!","fullName":"Student Test","role":"STUDENT","branch":"CSE","section":"A","year":3,"semester":6,"rollNo":"2200290100777","fatherName":"Father Name","employeeId":"EMP-IGNORED"}"""
        }.andExpect {
            status { isCreated() }
            jsonPath("$.role") { value("STUDENT") }
            jsonPath("$.rollNo") { value("2200290100777") }
            jsonPath("$.fatherName") { value("Father Name") }
            jsonPath("$.year") { value(3) }
            jsonPath("$.employeeId") { doesNotExist() }
        }

        // Approve faculty and test Employee ID profile change approval workflow
        val pendingFac = userRepository.findByEmail(facEmail)!!
        mockMvc.patch("/api/admin/users/${pendingFac.id}/approve") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.employeeId") { value(empId) }
        }

        val facToken = jwtService.generateAccessToken(pendingFac.id!!, pendingFac.email, pendingFac.role)
        val nextEmpId = "EMP-NEW-$suffix"

        mockMvc.put("/api/profile/me") {
            header("Authorization", "Bearer $facToken")
            contentType = MediaType.APPLICATION_JSON
            content = """{"employeeId":"$nextEmpId","fatherName":"Ignored"}"""
        }.andExpect {
            status { isOk() }
            jsonPath("$.appliedImmediately") { value(false) }
            jsonPath("$.pendingRequest.employeeId") { value(nextEmpId) }
            jsonPath("$.pendingRequest.changes[0].field") { value("employeeId") }
            jsonPath("$.pendingRequest.changes[0].label") { value("Employee ID") }
        }

        val changeReq = profileChangeRequestRepository.findFirstByUserIdAndStatusOrderByCreatedAtDesc(
            pendingFac.id!!,
            com.secureattend.common.entity.ProfileChangeStatus.PENDING
        )!!

        mockMvc.post("/api/admin/profile-changes/${changeReq.id}/approve") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.status") { value("APPROVED") }
        }

        mockMvc.get("/api/admin/users/${pendingFac.id}") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.employeeId") { value(nextEmpId) }
            jsonPath("$.rollNo") { doesNotExist() }
            jsonPath("$.fatherName") { doesNotExist() }
        }
    }

    @Test
    fun `unauthenticated or expired JWT returns 401 while wrong role returns 403 on admin course creation`() {
        val code = "SEC-${UUID.randomUUID().toString().take(4).uppercase()}"
        val payload = """{"code":"$code","name":"ML","branch":"MCA","year":2,"semester":3,"section":"A"}"""

        // Missing token -> 401 (not 403)
        mockMvc.post("/api/admin/courses") {
            contentType = MediaType.APPLICATION_JSON
            content = payload
        }.andExpect {
            status { isUnauthorized() }
            jsonPath("$.error") { value("UNAUTHORIZED") }
        }

        // Invalid / expired token -> 401 so client refresh interceptor runs
        mockMvc.post("/api/admin/courses") {
            header("Authorization", "Bearer invalid.jwt.token")
            contentType = MediaType.APPLICATION_JSON
            content = payload
        }.andExpect {
            status { isUnauthorized() }
            jsonPath("$.error") { value("UNAUTHORIZED") }
        }

        val faculty = userRepository.save(
            User(
                email = "fac_sec_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Faculty User",
                role = UserRole.FACULTY,
                status = UserStatus.ACTIVE,
                branch = "MCA"
            )
        )
        val facToken = jwtService.generateAccessToken(faculty.id!!, faculty.email, faculty.role)

        // Authenticated non-admin -> 403 Forbidden
        mockMvc.post("/api/admin/courses") {
            header("Authorization", "Bearer $facToken")
            contentType = MediaType.APPLICATION_JSON
            content = payload
        }.andExpect {
            status { isForbidden() }
            jsonPath("$.error") { value("FORBIDDEN") }
        }

        val admin = userRepository.save(
            User(
                email = "adm_sec_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Admin User",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val adminToken = jwtService.generateAccessToken(admin.id!!, admin.email, admin.role)

        // Authenticated admin -> 201 Created
        mockMvc.post("/api/admin/courses") {
            header("Authorization", "Bearer $adminToken")
            contentType = MediaType.APPLICATION_JSON
            content = payload
        }.andExpect {
            status { isCreated() }
            jsonPath("$.code") { value(code) }
            jsonPath("$.section") { value("A") }
        }
    }

    @Test
    fun `course enrollment and bulk enroll only allow students matching branch, year, semester, and section`() {
        val admin = userRepository.save(
            User(
                email = "adm_enr_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Admin Enroll",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val adminToken = jwtService.generateAccessToken(admin.id!!, admin.email, admin.role)

        val uniqueBranch = "MCA-${UUID.randomUUID().toString().take(4).uppercase()}"
        val course = courseRepository.save(
            Course(
                code = "MCA-${UUID.randomUUID().toString().take(4).uppercase()}",
                name = "ML Cohort Course",
                branch = uniqueBranch,
                year = 2,
                semester = 3,
                section = "C",
                createdBy = admin.id!!
            )
        )

        val matchingStudent = userRepository.save(
            User(
                email = "match_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Matching Student",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = uniqueBranch,
                year = 2,
                semester = 3,
                section = "C"
            )
        )
        val wrongYearStudent = userRepository.save(
            User(
                email = "wyear_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Wrong Year Student",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = uniqueBranch,
                year = 1,
                semester = 3,
                section = "C"
            )
        )
        val wrongSemStudent = userRepository.save(
            User(
                email = "wsem_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Wrong Sem Student",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = uniqueBranch,
                year = 2,
                semester = 4,
                section = "C"
            )
        )
        val wrongSectionStudent = userRepository.save(
            User(
                email = "wsec_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Wrong Section Student",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = uniqueBranch,
                year = 2,
                semester = 3,
                section = "D"
            )
        )

        // Preview only counts the student matching branch + year + semester + section
        mockMvc.get("/api/admin/courses/${course.id}/enroll-preview") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.totalBranchStudents") { value(1) }
            jsonPath("$.newToEnrollCount") { value(1) }
            jsonPath("$.year") { value(2) }
            jsonPath("$.semester") { value(3) }
            jsonPath("$.section") { value("C") }
        }

        // Manual enroll rejects wrong year, wrong semester, and wrong section
        mockMvc.post("/api/admin/courses/${course.id}/enroll") {
            header("Authorization", "Bearer $adminToken")
            contentType = MediaType.APPLICATION_JSON
            content = """{"studentIds":["${wrongYearStudent.id}"]}"""
        }.andExpect {
            status { isBadRequest() }
        }

        mockMvc.post("/api/admin/courses/${course.id}/enroll") {
            header("Authorization", "Bearer $adminToken")
            contentType = MediaType.APPLICATION_JSON
            content = """{"studentIds":["${wrongSemStudent.id}"]}"""
        }.andExpect {
            status { isBadRequest() }
        }

        mockMvc.post("/api/admin/courses/${course.id}/enroll") {
            header("Authorization", "Bearer $adminToken")
            contentType = MediaType.APPLICATION_JSON
            content = """{"studentIds":["${wrongSectionStudent.id}"]}"""
        }.andExpect {
            status { isBadRequest() }
        }

        // Bulk enroll only enrolls the matching student
        mockMvc.post("/api/admin/courses/${course.id}/enroll-branch") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.enrolledCount") { value(1) }
            jsonPath("$.totalBranchStudents") { value(1) }
        }

        mockMvc.get("/api/admin/courses/${course.id}/students") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.length()") { value(1) }
            jsonPath("$[0].id") { value(matchingStudent.id.toString()) }
        }
    }

    @Test
    fun `course enrolledCount excludes orphaned enrollments and non-student users and matches students list`() {
        val admin = userRepository.save(
            User(
                email = "adm_cnt_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Admin Count",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val faculty = userRepository.save(
            User(
                email = "fac_cnt_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Faculty NonStudent",
                role = UserRole.FACULTY,
                status = UserStatus.ACTIVE,
                branch = "MCA"
            )
        )
        val student = userRepository.save(
            User(
                email = "stu_cnt_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Real Student",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = "MCA",
                year = 2,
                semester = 3,
                section = "C"
            )
        )
        val courseCode = "CNT-${UUID.randomUUID().toString().take(4).uppercase()}"
        val course = courseRepository.save(
            Course(
                code = courseCode,
                name = "Count Integrity ML",
                branch = "MCA",
                year = 2,
                semester = 3,
                section = "C",
                facultyId = faculty.id,
                createdBy = admin.id!!
            )
        )

        // Valid student enrollment + non-student (faculty) row + orphaned deleted-user UUID row
        courseEnrollmentRepository.save(
            CourseEnrollment(id = CourseEnrollmentId(studentId = student.id!!, courseId = course.id!!))
        )
        courseEnrollmentRepository.save(
            CourseEnrollment(id = CourseEnrollmentId(studentId = faculty.id!!, courseId = course.id!!))
        )
        courseEnrollmentRepository.save(
            CourseEnrollment(id = CourseEnrollmentId(studentId = UUID.randomUUID(), courseId = course.id!!))
        )

        val adminToken = jwtService.generateAccessToken(admin.id!!, admin.email, admin.role)

        mockMvc.get("/api/admin/courses?search=$courseCode") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.content[0].id") { value(course.id.toString()) }
            jsonPath("$.content[0].enrolledCount") { value(1) }
        }

        mockMvc.get("/api/admin/courses/${course.id}/students") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.length()") { value(1) }
            jsonPath("$[0].id") { value(student.id.toString()) }
        }
    }

    @Test
    fun `rejectUser cleans up course_enrollments rows before deleting user`() {
        val admin = userRepository.save(
            User(
                email = "adm_rej_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Admin Reject",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val pendingStudent = userRepository.save(
            User(
                email = "pend_rej_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Pending Student",
                role = UserRole.STUDENT,
                status = UserStatus.PENDING
            )
        )
        val course = courseRepository.save(
            Course(
                code = "REJ-${UUID.randomUUID().toString().take(4).uppercase()}",
                name = "Reject Cleanup Course",
                branch = "MCA",
                year = 2,
                semester = 3,
                section = "C",
                createdBy = admin.id!!
            )
        )
        courseEnrollmentRepository.save(
            CourseEnrollment(id = CourseEnrollmentId(studentId = pendingStudent.id!!, courseId = course.id!!))
        )

        val adminToken = jwtService.generateAccessToken(admin.id!!, admin.email, admin.role)
        mockMvc.delete("/api/admin/users/${pendingStudent.id}/reject") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isNoContent() }
        }

        assertEquals(0, courseEnrollmentRepository.findByIdStudentId(pendingStudent.id!!).size)
        assertEquals(0L, courseEnrollmentRepository.countEnrolledStudentsByCourseId(course.id!!))
    }

    @Test
    fun `session qr-token endpoint returns rotating QR ID resolving to the same signed JWT`() {
        val admin = userRepository.save(
            User(
                email = "adm_qr_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Admin QR",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val faculty = userRepository.save(
            User(
                email = "fac_qr_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Faculty QR",
                role = UserRole.FACULTY,
                status = UserStatus.ACTIVE,
                branch = "MCA"
            )
        )
        val course = courseRepository.save(
            Course(
                code = "QR-${UUID.randomUUID().toString().take(4).uppercase()}",
                name = "QR ID Test Course",
                branch = "MCA",
                year = 2,
                semester = 3,
                section = "C",
                facultyId = faculty.id,
                createdBy = admin.id!!
            )
        )
        val session = sessionRepository.save(
            Session(
                courseId = course.id!!,
                facultyId = faculty.id!!,
                geofenceLat = 28.7520,
                geofenceLon = 77.4987,
                geofenceRadiusMeters = 100,
                qrRotationSeconds = 15,
                status = SessionStatus.ACTIVE
            )
        )
        qrTokenService.startRotation(session)
        try {
            val facultyToken = jwtService.generateAccessToken(faculty.id!!, faculty.email, faculty.role)
            val body = mockMvc.get("/api/sessions/${session.id}/qr-token") {
                header("Authorization", "Bearer $facultyToken")
            }.andExpect {
                status { isOk() }
                jsonPath("$.token") { isString() }
                jsonPath("$.qrId") { isString() }
            }.andReturn().response.contentAsString

            val node = ObjectMapper().readTree(body)
            val token = node.get("token").asText()
            val qrId = node.get("qrId").asText()
            assertTrue(Regex("^[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}$").matches(qrId))
            assertEquals(session.id!! to token, qrTokenService.resolveQrToken(qrId))
        } finally {
            qrTokenService.stopRotation(session.id!!)
        }
    }

    @Test
    fun `faculty can edit active session settings and student check-location reflects changes immediately without disrupting marked attendance`() {
        val admin = userRepository.save(
            User(
                email = "adm_set_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Admin Settings",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val faculty = userRepository.save(
            User(
                email = "fac_set_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Faculty Owner",
                role = UserRole.FACULTY,
                status = UserStatus.ACTIVE,
                branch = "MCA"
            )
        )
        val otherFaculty = userRepository.save(
            User(
                email = "ofac_set_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Other Faculty",
                role = UserRole.FACULTY,
                status = UserStatus.ACTIVE,
                branch = "MCA"
            )
        )
        val enrolledStudent = userRepository.save(
            User(
                email = "estu_set_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Enrolled Student",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = "MCA",
                year = 2,
                semester = 3,
                section = "C"
            )
        )
        val unenrolledStudent = userRepository.save(
            User(
                email = "ustu_set_${UUID.randomUUID().toString().take(6)}@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Unenrolled Student",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = "CSE"
            )
        )
        val course = courseRepository.save(
            Course(
                code = "SET-${UUID.randomUUID().toString().take(4).uppercase()}",
                name = "Live Settings Course",
                branch = "MCA",
                year = 2,
                semester = 3,
                section = "C",
                facultyId = faculty.id,
                createdBy = admin.id!!
            )
        )
        courseEnrollmentRepository.save(
            CourseEnrollment(id = CourseEnrollmentId(studentId = enrolledStudent.id!!, courseId = course.id!!))
        )

        val session = sessionRepository.save(
            Session(
                courseId = course.id!!,
                facultyId = faculty.id!!,
                geofenceLat = 28.7520,
                geofenceLon = 77.4987,
                geofenceRadiusMeters = 200,
                qrRotationSeconds = 10,
                status = SessionStatus.ACTIVE
            )
        )
        // Pre-existing marked attendance record must stay intact after settings update
        val existingScan = scanRepository.save(
            Scan(
                sessionId = session.id!!,
                studentId = enrolledStudent.id!!,
                finalStatus = ScanStatus.PRESENT,
                deviceFingerprint = "fp-already-marked",
                locationLat = 28.7520,
                locationLon = 77.4987
            )
        )

        val facultyToken = jwtService.generateAccessToken(faculty.id!!, faculty.email, faculty.role)
        val otherFacultyToken = jwtService.generateAccessToken(otherFaculty.id!!, otherFaculty.email, otherFaculty.role)
        val studentToken = jwtService.generateAccessToken(enrolledStudent.id!!, enrolledStudent.email, enrolledStudent.role)
        val unenrolledToken = jwtService.generateAccessToken(unenrolledStudent.id!!, unenrolledStudent.email, unenrolledStudent.role)

        qrTokenService.startRotation(session)
        try {
            // Unassigned faculty cannot edit settings
            mockMvc.patch("/api/sessions/${session.id}/settings") {
                header("Authorization", "Bearer $otherFacultyToken")
                contentType = MediaType.APPLICATION_JSON
                content = """{"qrRotationSeconds":25,"geofenceRadiusMeters":50}"""
            }.andExpect {
                status { isForbidden() }
            }

            // Invalid coordinates and bounds are rejected
            mockMvc.patch("/api/sessions/${session.id}/settings") {
                header("Authorization", "Bearer $facultyToken")
                contentType = MediaType.APPLICATION_JSON
                content = """{"geofenceLat":120.0}"""
            }.andExpect {
                status { isBadRequest() }
            }

            mockMvc.patch("/api/sessions/${session.id}/settings") {
                header("Authorization", "Bearer $facultyToken")
                contentType = MediaType.APPLICATION_JSON
                content = """{"qrRotationSeconds":2,"geofenceRadiusMeters":5}"""
            }.andExpect {
                status { isBadRequest() }
            }

            // Student dashboard exposes geofenceRadiusMeters & qrRotationSeconds without leaking classroom coordinates
            mockMvc.get("/api/scan/my-dashboard") {
                header("Authorization", "Bearer $studentToken")
            }.andExpect {
                status { isOk() }
                jsonPath("$.activeSessions[0].geofenceRadiusMeters") { value(200) }
                jsonPath("$.activeSessions[0].qrRotationSeconds") { value(10) }
                jsonPath("$.activeSessions[0].geofenceLat") { doesNotExist() }
                jsonPath("$.activeSessions[0].geofenceLon") { doesNotExist() }
            }

            // Unenrolled student cannot check geofence for this session
            mockMvc.post("/api/scan/check-location") {
                header("Authorization", "Bearer $unenrolledToken")
                contentType = MediaType.APPLICATION_JSON
                content = """{"sessionId":"${session.id}","latitude":28.7520,"longitude":77.4987}"""
            }.andExpect {
                status { isForbidden() }
            }

            // Point ~111m north of center is initially INSIDE 200m radius
            mockMvc.post("/api/scan/check-location") {
                header("Authorization", "Bearer $studentToken")
                contentType = MediaType.APPLICATION_JSON
                content = """{"sessionId":"${session.id}","latitude":28.7530,"longitude":77.4987}"""
            }.andExpect {
                status { isOk() }
                jsonPath("$.withinGeofence") { value(true) }
                jsonPath("$.radiusMeters") { value(200) }
                jsonPath("$.distanceMeters") { doesNotExist() }
                jsonPath("$.message") { value("Within classroom geofence") }
            }

            // Owner faculty shrinks geofence radius to 50m and changes QR rotation to 25s
            mockMvc.patch("/api/sessions/${session.id}/settings") {
                header("Authorization", "Bearer $facultyToken")
                contentType = MediaType.APPLICATION_JSON
                content = """{"geofenceLat":28.7520,"geofenceLon":77.4987,"geofenceRadiusMeters":50,"qrRotationSeconds":25}"""
            }.andExpect {
                status { isOk() }
                jsonPath("$.geofenceRadiusMeters") { value(50) }
                jsonPath("$.qrRotationSeconds") { value(25) }
                jsonPath("$.attendanceSummary.present") { value(1) }
            }

            // List sessions includes updated settings
            mockMvc.get("/api/sessions?status=ACTIVE") {
                header("Authorization", "Bearer $facultyToken")
            }.andExpect {
                status { isOk() }
                jsonPath("$.content[?(@.id=='${session.id}')].geofenceRadiusMeters") { value(50) }
                jsonPath("$.content[?(@.id=='${session.id}')].qrRotationSeconds") { value(25) }
            }

            // QR token endpoint immediately reflects new rotationSeconds
            mockMvc.get("/api/sessions/${session.id}/qr-token") {
                header("Authorization", "Bearer $facultyToken")
            }.andExpect {
                status { isOk() }
                jsonPath("$.rotationSeconds") { value(25) }
            }

            // Same ~111m point is now OUTSIDE the updated 50m radius immediately
            mockMvc.post("/api/scan/check-location") {
                header("Authorization", "Bearer $studentToken")
                contentType = MediaType.APPLICATION_JSON
                content = """{"sessionId":"${session.id}","latitude":28.7530,"longitude":77.4987}"""
            }.andExpect {
                status { isOk() }
                jsonPath("$.withinGeofence") { value(false) }
                jsonPath("$.radiusMeters") { value(50) }
            }

            // Previously marked scan remains intact and PRESENT
            val persistedScan = scanRepository.findById(existingScan.id!!).orElseThrow()
            assertEquals(ScanStatus.PRESENT, persistedScan.finalStatus)
        } finally {
            qrTokenService.stopRotation(session.id!!)
        }
    }

    @Test
    fun `admin delete user cleans student scan history and fails cleanly with 400 for owners`() {
        val suffix = UUID.randomUUID().toString().take(6)
        val admin = userRepository.save(
            User(
                email = "adm_del_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Delete Test Admin",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val creatorAdmin = userRepository.save(
            User(
                email = "adm_creator_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Course Creator Admin",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val sessionOwnerFaculty = userRepository.save(
            User(
                email = "fac_owner_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Session Owner Faculty",
                role = UserRole.FACULTY,
                status = UserStatus.ACTIVE,
                branch = "CSE"
            )
        )
        val reviewerFaculty = userRepository.save(
            User(
                email = "fac_rev_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Reviewer Faculty",
                role = UserRole.FACULTY,
                status = UserStatus.ACTIVE,
                branch = "CSE"
            )
        )
        val studentToDelete = userRepository.save(
            User(
                email = "stu_del_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Student With Scans",
                role = UserRole.STUDENT,
                status = UserStatus.DEACTIVATED,
                branch = "CSE"
            )
        )
        val otherStudent = userRepository.save(
            User(
                email = "stu_keep_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Remaining Student",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = "CSE"
            )
        )
        val course = courseRepository.save(
            Course(
                code = "DEL-${suffix.uppercase()}",
                name = "Delete User Test Course",
                branch = "CSE",
                facultyId = reviewerFaculty.id,
                createdBy = creatorAdmin.id!!
            )
        )
        courseEnrollmentRepository.save(
            CourseEnrollment(id = CourseEnrollmentId(studentId = studentToDelete.id!!, courseId = course.id!!))
        )
        val session = sessionRepository.save(
            Session(
                courseId = course.id!!,
                facultyId = sessionOwnerFaculty.id!!,
                geofenceLat = 28.7520,
                geofenceLon = 77.4987,
                geofenceRadiusMeters = 50,
                qrRotationSeconds = 10,
                status = SessionStatus.CLOSED
            )
        )
        val deletedStudentScan = scanRepository.save(
            Scan(
                sessionId = session.id!!,
                studentId = studentToDelete.id!!,
                finalStatus = ScanStatus.FLAGGED,
                deviceFingerprint = "fp-del-$suffix",
                locationLat = 28.7520,
                locationLon = 77.4987
            )
        )
        scanLayerResultRepository.save(
            ScanLayerResult(
                scanId = deletedStudentScan.id!!,
                layerName = "FACE_VERIFICATION",
                passed = false,
                score = 0.25,
                detail = "Flagged test scan"
            )
        )
        reviewQueueRepository.save(
            ReviewQueueEntry(
                scanId = deletedStudentScan.id!!,
                flaggedReason = "Test review entry",
                reviewedBy = reviewerFaculty.id,
                reviewDecision = ReviewDecision.REJECTED
            )
        )
        anomalyScanFeatureRepository.save(
            AnomalyScanFeature(
                scanId = deletedStudentScan.id!!,
                studentId = studentToDelete.id!!,
                timeOfDay = 10.5,
                dayOfWeek = 1,
                locationLat = 28.7520,
                locationLon = 77.4987,
                faceSimilarity = 0.25,
                anomalyScore = 0.8
            )
        )
        facePhotoRepository.save(
            FacePhoto(
                photoType = FacePhotoType.SCAN,
                referenceId = deletedStudentScan.id!!,
                contentType = "image/jpeg",
                imageBytes = byteArrayOf(1, 2, 3)
            )
        )

        val otherStudentScan = scanRepository.save(
            Scan(
                sessionId = session.id!!,
                studentId = otherStudent.id!!,
                finalStatus = ScanStatus.FLAGGED,
                deviceFingerprint = "fp-keep-$suffix",
                locationLat = 28.7520,
                locationLon = 77.4987
            )
        )
        val keptReview = reviewQueueRepository.save(
            ReviewQueueEntry(
                scanId = otherStudentScan.id!!,
                flaggedReason = "Reviewed by faculty who will be deleted",
                reviewedBy = reviewerFaculty.id,
                reviewDecision = ReviewDecision.APPROVED
            )
        )

        val adminToken = jwtService.generateAccessToken(admin.id!!, admin.email, admin.role)

        // Deleting a student with scans, layer results, review queue, anomaly features, and scan photos returns 204
        mockMvc.delete("/api/admin/users/${studentToDelete.id}") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isNoContent() }
        }
        assertTrue(userRepository.findById(studentToDelete.id!!).isEmpty)
        assertTrue(scanRepository.findByStudentId(studentToDelete.id!!).isEmpty())
        assertTrue(scanLayerResultRepository.findByScanId(deletedStudentScan.id!!).isEmpty())
        assertEquals(null, reviewQueueRepository.findByScanId(deletedStudentScan.id!!))
        assertEquals(null, facePhotoRepository.findByPhotoTypeAndReferenceId(FacePhotoType.SCAN, deletedStudentScan.id!!))

        // Deleting a reviewer faculty clears reviewedBy on surviving review entries and unassigns courses
        mockMvc.delete("/api/admin/users/${reviewerFaculty.id}") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isNoContent() }
        }
        assertTrue(userRepository.findById(reviewerFaculty.id!!).isEmpty)
        assertEquals(null, reviewQueueRepository.findById(keptReview.id!!).orElseThrow().reviewedBy)
        assertEquals(null, courseRepository.findById(course.id!!).orElseThrow().facultyId)

        // Deleting a faculty who owns lecture sessions returns 400 (not 500) and keeps account intact
        mockMvc.delete("/api/admin/users/${sessionOwnerFaculty.id}") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isBadRequest() }
        }
        assertTrue(userRepository.existsById(sessionOwnerFaculty.id!!))

        // Deleting an admin who created courses returns 400 (not 500) and keeps account intact
        mockMvc.delete("/api/admin/users/${creatorAdmin.id}") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isBadRequest() }
        }
        assertTrue(userRepository.existsById(creatorAdmin.id!!))
    }

    @Test
    fun `attendance percentage excludes sessions held before student enrolled and counts approved flagged scan once`() {
        val suffix = UUID.randomUUID().toString().take(6)
        val now = java.time.Instant.now()

        val admin = userRepository.save(
            User(
                email = "adm_att_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Attendance Admin",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val faculty = userRepository.save(
            User(
                email = "fac_att_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Attendance Faculty",
                role = UserRole.FACULTY,
                status = UserStatus.ACTIVE,
                branch = "MCA"
            )
        )
        val earlyStudent = userRepository.save(
            User(
                email = "stu_early_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Early Student",
                rollNo = "001",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = "MCA"
            )
        )
        val lateStudent = userRepository.save(
            User(
                email = "stu_late_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Late Student",
                rollNo = "002",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = "MCA"
            )
        )
        val course = courseRepository.save(
            Course(
                code = "ATT-${suffix.uppercase()}",
                name = "Attendance Calculation Course",
                branch = "MCA",
                facultyId = faculty.id,
                createdBy = admin.id!!
            )
        )
        courseEnrollmentRepository.save(
            CourseEnrollment(
                id = CourseEnrollmentId(studentId = earlyStudent.id!!, courseId = course.id!!),
                enrolledAt = now.minusSeconds(1200)
            )
        )
        courseEnrollmentRepository.save(
            CourseEnrollment(
                id = CourseEnrollmentId(studentId = lateStudent.id!!, courseId = course.id!!),
                enrolledAt = now.minusSeconds(480)
            )
        )

        // Session 1 started BEFORE lateStudent enrolled (earlyStudent attended; lateStudent was not enrolled yet)
        val sessionBeforeEnrollment = sessionRepository.save(
            Session(
                courseId = course.id!!,
                facultyId = faculty.id!!,
                geofenceLat = 28.7520,
                geofenceLon = 77.4987,
                geofenceRadiusMeters = 50,
                qrRotationSeconds = 10,
                status = SessionStatus.CLOSED,
                startedAt = now.minusSeconds(600),
                closedAt = now.minusSeconds(470)
            )
        )
        scanRepository.save(
            Scan(
                sessionId = sessionBeforeEnrollment.id!!,
                studentId = earlyStudent.id!!,
                finalStatus = ScanStatus.PRESENT,
                deviceFingerprint = "fp-early-$suffix",
                locationLat = 28.7520,
                locationLon = 77.4987
            )
        )

        // Session 2 started AFTER lateStudent enrolled; lateStudent initially FLAGGED then APPROVED to PRESENT
        val sessionFlaggedThenApproved = sessionRepository.save(
            Session(
                courseId = course.id!!,
                facultyId = faculty.id!!,
                geofenceLat = 28.7520,
                geofenceLon = 77.4987,
                geofenceRadiusMeters = 50,
                qrRotationSeconds = 10,
                status = SessionStatus.CLOSED,
                startedAt = now.minusSeconds(300),
                closedAt = now.minusSeconds(180)
            )
        )
        val flaggedScan = scanRepository.save(
            Scan(
                sessionId = sessionFlaggedThenApproved.id!!,
                studentId = lateStudent.id!!,
                finalStatus = ScanStatus.FLAGGED,
                deviceFingerprint = "fp-late-1-$suffix",
                locationLat = 28.7520,
                locationLon = 77.4987
            )
        )
        reviewQueueRepository.save(
            ReviewQueueEntry(
                scanId = flaggedScan.id!!,
                flaggedReason = "Liveness check failed"
            )
        )

        // Session 3 started AFTER lateStudent enrolled; lateStudent marked PRESENT directly
        val sessionPresent = sessionRepository.save(
            Session(
                courseId = course.id!!,
                facultyId = faculty.id!!,
                geofenceLat = 28.7520,
                geofenceLon = 77.4987,
                geofenceRadiusMeters = 50,
                qrRotationSeconds = 10,
                status = SessionStatus.ACTIVE,
                startedAt = now.minusSeconds(120)
            )
        )
        scanRepository.save(
            Scan(
                sessionId = sessionPresent.id!!,
                studentId = lateStudent.id!!,
                finalStatus = ScanStatus.PRESENT,
                deviceFingerprint = "fp-late-2-$suffix",
                locationLat = 28.7520,
                locationLon = 77.4987
            )
        )

        val adminToken = jwtService.generateAccessToken(admin.id!!, admin.email, admin.role)
        val facultyToken = jwtService.generateAccessToken(faculty.id!!, faculty.email, faculty.role)
        val lateStudentToken = jwtService.generateAccessToken(lateStudent.id!!, lateStudent.email, lateStudent.role)

        // Faculty approves the flagged scan
        mockMvc.patch("/api/review/${flaggedScan.id}") {
            header("Authorization", "Bearer $facultyToken")
            contentType = MediaType.APPLICATION_JSON
            content = """{"decision":"APPROVED","notes":"Verified in class"}"""
        }.andExpect {
            status { isOk() }
            jsonPath("$.newStatus") { value("PRESENT") }
        }

        // Student dashboard: 2 / 2 = 100.0% (excludes Session 1 held before enrollment)
        mockMvc.get("/api/scan/my-dashboard") {
            header("Authorization", "Bearer $lateStudentToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.overallPercentage") { value(100.0) }
            jsonPath("$.totalAttended") { value(2) }
            jsonPath("$.totalSessions") { value(2) }
            jsonPath("$.courses[0].attendedSessions") { value(2) }
            jsonPath("$.courses[0].flaggedSessions") { value(0) }
            jsonPath("$.courses[0].totalSessions") { value(2) }
            jsonPath("$.courses[0].attendancePercentage") { value(100.0) }
        }

        // Faculty student detail matches 2 / 2 = 100.0%
        mockMvc.get("/api/faculty/students/${lateStudent.id}") {
            header("Authorization", "Bearer $facultyToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.assignedCourses[0].attendedSessions") { value(2) }
            jsonPath("$.assignedCourses[0].flaggedSessions") { value(0) }
            jsonPath("$.assignedCourses[0].totalSessions") { value(2) }
            jsonPath("$.assignedCourses[0].attendancePercentage") { value(100.0) }
        }

        // Admin course attendance matrix shows "—" for pre-enrollment session and 2/2 = 100.0% for lateStudent,
        // while earlyStudent remains 1/3 = 33.3%
        mockMvc.get("/api/admin/courses/${course.id}/attendance-matrix") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.students[?(@.studentId=='${earlyStudent.id}')].attendedCount") { value(1) }
            jsonPath("$.students[?(@.studentId=='${earlyStudent.id}')].totalSessions") { value(3) }
            jsonPath("$.students[?(@.studentId=='${earlyStudent.id}')].attendancePercentage") { value(33.3) }
            jsonPath("$.students[?(@.studentId=='${lateStudent.id}')].marks[0]") { value("—") }
            jsonPath("$.students[?(@.studentId=='${lateStudent.id}')].marks[1]") { value("P") }
            jsonPath("$.students[?(@.studentId=='${lateStudent.id}')].marks[2]") { value("P") }
            jsonPath("$.students[?(@.studentId=='${lateStudent.id}')].attendedCount") { value(2) }
            jsonPath("$.students[?(@.studentId=='${lateStudent.id}')].totalSessions") { value(2) }
            jsonPath("$.students[?(@.studentId=='${lateStudent.id}')].attendancePercentage") { value(100.0) }
        }

        // Shortage report includes earlyStudent (33.3%) and excludes lateStudent (100.0%)
        mockMvc.get("/api/admin/reports/shortages?threshold=75") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$[?(@.studentId=='${earlyStudent.id}' && @.courseId=='${course.id}')]") { isNotEmpty() }
            jsonPath("$[?(@.studentId=='${lateStudent.id}' && @.courseId=='${course.id}')]") { isEmpty() }
        }
    }

    @Test
    fun `admin can unassign faculty from course and course deletion returns 400 when sessions exist`() {
        val suffix = UUID.randomUUID().toString().take(6)
        val admin = userRepository.save(
            User(
                email = "adm_crs_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Course Admin",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val faculty = userRepository.save(
            User(
                email = "fac_crs_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Course Faculty",
                role = UserRole.FACULTY,
                status = UserStatus.ACTIVE,
                branch = "CSE"
            )
        )
        val student = userRepository.save(
            User(
                email = "stu_crs_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Course Student",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = "CSE"
            )
        )
        val deletableCourse = courseRepository.save(
            Course(
                code = "CDEL-${suffix.uppercase()}",
                name = "Course Without Sessions",
                branch = "CSE",
                facultyId = faculty.id,
                createdBy = admin.id!!
            )
        )
        courseEnrollmentRepository.save(
            CourseEnrollment(id = CourseEnrollmentId(studentId = student.id!!, courseId = deletableCourse.id!!))
        )

        val protectedCourse = courseRepository.save(
            Course(
                code = "CKEEP-${suffix.uppercase()}",
                name = "Course With Sessions",
                branch = "CSE",
                facultyId = faculty.id,
                createdBy = admin.id!!
            )
        )
        sessionRepository.save(
            Session(
                courseId = protectedCourse.id!!,
                facultyId = faculty.id!!,
                geofenceLat = 28.7520,
                geofenceLon = 77.4987,
                geofenceRadiusMeters = 50,
                qrRotationSeconds = 10,
                status = SessionStatus.CLOSED
            )
        )

        val adminToken = jwtService.generateAccessToken(admin.id!!, admin.email, admin.role)

        // Omitting facultyId and clearFaculty keeps existing assignment
        mockMvc.put("/api/admin/courses/${deletableCourse.id}") {
            header("Authorization", "Bearer $adminToken")
            contentType = MediaType.APPLICATION_JSON
            content = """{"name":"Course Without Sessions Updated"}"""
        }.andExpect {
            status { isOk() }
            jsonPath("$.facultyId") { value(faculty.id.toString()) }
        }

        // Passing clearFaculty=true unassigns faculty from course
        mockMvc.put("/api/admin/courses/${deletableCourse.id}") {
            header("Authorization", "Bearer $adminToken")
            contentType = MediaType.APPLICATION_JSON
            content = """{"clearFaculty":true}"""
        }.andExpect {
            status { isOk() }
            jsonPath("$.facultyId") { doesNotExist() }
            jsonPath("$.facultyName") { doesNotExist() }
        }
        assertEquals(null, courseRepository.findById(deletableCourse.id!!).orElseThrow().facultyId)

        // Deleting a course with existing sessions returns 400 (not 500) and keeps the course intact
        mockMvc.delete("/api/admin/courses/${protectedCourse.id}") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isBadRequest() }
        }
        assertTrue(courseRepository.existsById(protectedCourse.id!!))

        // Deleting a course with enrollments but no sessions returns 204 and cleans up enrollments
        mockMvc.delete("/api/admin/courses/${deletableCourse.id}") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isNoContent() }
        }
        assertTrue(courseRepository.findById(deletableCourse.id!!).isEmpty)
        assertTrue(courseEnrollmentRepository.findByIdCourseId(deletableCourse.id!!).isEmpty())
    }

    @Test
    fun `assigned faculty and admin can remove student face embedding and enrolled photo`() {
        val suffix = UUID.randomUUID().toString().take(6)
        val admin = userRepository.save(
            User(
                email = "adm_face_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Face Admin",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val assignedFaculty = userRepository.save(
            User(
                email = "fac_face_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Assigned Face Faculty",
                role = UserRole.FACULTY,
                status = UserStatus.ACTIVE,
                branch = "CSE"
            )
        )
        val otherFaculty = userRepository.save(
            User(
                email = "fac_other_face_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Other Faculty",
                role = UserRole.FACULTY,
                status = UserStatus.ACTIVE,
                branch = "CSE"
            )
        )
        val student = userRepository.save(
            User(
                email = "stu_face_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Face Student",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = "CSE"
            )
        )
        val course = courseRepository.save(
            Course(
                code = "FACE-${suffix.uppercase()}",
                name = "Biometrics Course",
                branch = "CSE",
                facultyId = assignedFaculty.id,
                createdBy = admin.id!!
            )
        )
        courseEnrollmentRepository.save(
            CourseEnrollment(id = CourseEnrollmentId(studentId = student.id!!, courseId = course.id!!))
        )

        val fakeEmbedding = ByteArray(512 * 4) { 1 }
        val fakePhoto = byteArrayOf(1, 2, 3, 4)

        faceEmbeddingRepository.save(FaceEmbedding(studentId = student.id!!, embedding = fakeEmbedding))
        facePhotoRepository.save(
            FacePhoto(
                photoType = FacePhotoType.ENROLLED,
                referenceId = student.id!!,
                contentType = "image/jpeg",
                imageBytes = fakePhoto
            )
        )

        val adminToken = jwtService.generateAccessToken(admin.id!!, admin.email, admin.role)
        val assignedFacultyToken = jwtService.generateAccessToken(assignedFaculty.id!!, assignedFaculty.email, assignedFaculty.role)
        val otherFacultyToken = jwtService.generateAccessToken(otherFaculty.id!!, otherFaculty.email, otherFaculty.role)
        val studentToken = jwtService.generateAccessToken(student.id!!, student.email, student.role)

        // Student and unassigned faculty are blocked
        mockMvc.delete("/api/admin/users/${student.id}/face") {
            header("Authorization", "Bearer $studentToken")
        }.andExpect { status { isForbidden() } }

        mockMvc.delete("/api/faculty/students/${student.id}/face") {
            header("Authorization", "Bearer $studentToken")
        }.andExpect { status { isForbidden() } }

        mockMvc.delete("/api/faculty/students/${student.id}/face") {
            header("Authorization", "Bearer $otherFacultyToken")
        }.andExpect { status { isForbidden() } }

        // Assigned faculty removes face embedding and enrolled reference photo
        mockMvc.delete("/api/faculty/students/${student.id}/face") {
            header("Authorization", "Bearer $assignedFacultyToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.studentId") { value(student.id.toString()) }
        }
        assertEquals(null, faceEmbeddingRepository.findByStudentId(student.id!!))
        assertEquals(null, facePhotoRepository.findByPhotoTypeAndReferenceId(FacePhotoType.ENROLLED, student.id!!))

        // Repeat removal returns 404
        mockMvc.delete("/api/faculty/students/${student.id}/face") {
            header("Authorization", "Bearer $assignedFacultyToken")
        }.andExpect { status { isNotFound() } }

        // Student enrollment status now reports faceEnrolled=false
        mockMvc.get("/api/enrollment/status") {
            header("Authorization", "Bearer $studentToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.faceEnrolled") { value(false) }
            jsonPath("$.enrollmentComplete") { value(false) }
        }

        // Re-enroll face data and verify Admin endpoint also removes it cleanly
        faceEmbeddingRepository.save(FaceEmbedding(studentId = student.id!!, embedding = fakeEmbedding))
        facePhotoRepository.save(
            FacePhoto(
                photoType = FacePhotoType.ENROLLED,
                referenceId = student.id!!,
                contentType = "image/jpeg",
                imageBytes = fakePhoto
            )
        )

        mockMvc.delete("/api/admin/users/${student.id}/face") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect { status { isNoContent() } }
        assertEquals(null, faceEmbeddingRepository.findByStudentId(student.id!!))
        assertEquals(null, facePhotoRepository.findByPhotoTypeAndReferenceId(FacePhotoType.ENROLLED, student.id!!))

        mockMvc.delete("/api/admin/users/${student.id}/face") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect { status { isNotFound() } }
    }

    @Test
    fun `admin approving pending student and faculty succeeds cleanly when email key is unset`() {
        val suffix = UUID.randomUUID().toString().take(6)
        val admin = userRepository.save(
            User(
                email = "adm_app_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Approval Admin",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val pendingStudent = userRepository.save(
            User(
                email = "stu_app_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Pending Student",
                role = UserRole.STUDENT,
                status = UserStatus.PENDING,
                branch = "MCA"
            )
        )
        val pendingFaculty = userRepository.save(
            User(
                email = "fac_app_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Pending Faculty",
                role = UserRole.FACULTY,
                status = UserStatus.PENDING,
                branch = "CSE",
                employeeId = "EMP-$suffix"
            )
        )
        val adminToken = jwtService.generateAccessToken(admin.id!!, admin.email, admin.role)

        mockMvc.patch("/api/admin/users/${pendingStudent.id}/approve") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.status") { value("ACTIVE") }
        }

        mockMvc.patch("/api/admin/users/${pendingFaculty.id}/approve") {
            header("Authorization", "Bearer $adminToken")
        }.andExpect {
            status { isOk() }
            jsonPath("$.status") { value("ACTIVE") }
        }
    }

    @Test
    fun `forgot and reset password flow validates hashed single-use expiring tokens`() {
        val suffix = UUID.randomUUID().toString().take(6)
        val email = "pwd_reset_$suffix@kiet.edu"
        val user = userRepository.save(
            User(
                email = email,
                username = "pwd_$suffix",
                passwordHash = passwordEncoder.encode("OldPass123!"),
                fullName = "Reset Test Student",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = "CSE"
            )
        )

        // Unknown email returns generic 200 (no account enumeration)
        mockMvc.post("/api/auth/forgot-password") {
            contentType = MediaType.APPLICATION_JSON
            content = """{"email":"nobody_$suffix@kiet.edu"}"""
        }.andExpect {
            status { isOk() }
            jsonPath("$.message") { isNotEmpty() }
        }

        // Registered email also returns generic 200 and stores a hashed token (never plaintext)
        mockMvc.post("/api/auth/forgot-password") {
            contentType = MediaType.APPLICATION_JSON
            content = """{"email":"$email"}"""
        }.andExpect {
            status { isOk() }
            jsonPath("$.message") { isNotEmpty() }
        }
        assertEquals(1, passwordResetTokenRepository.findByUserIdAndUsedAtIsNull(user.id!!).size)

        // Helper SHA-256 matching AuthController
        fun sha256(s: String): String =
            java.security.MessageDigest.getInstance("SHA-256")
                .digest(s.toByteArray(Charsets.UTF_8))
                .joinToString("") { "%02x".format(it) }

        // Invalid token is rejected with 400
        mockMvc.post("/api/auth/reset-password") {
            contentType = MediaType.APPLICATION_JSON
            content = """{"token":"invalid-token-value","newPassword":"NewStrongPass123!"}"""
        }.andExpect {
            status { isBadRequest() }
        }

        // Expired token is rejected with 400
        val expiredRaw = "expired-$suffix-token"
        passwordResetTokenRepository.save(
            PasswordResetToken(
                userId = user.id!!,
                tokenHash = sha256(expiredRaw),
                expiresAt = java.time.Instant.now().minusSeconds(60)
            )
        )
        mockMvc.post("/api/auth/reset-password") {
            contentType = MediaType.APPLICATION_JSON
            content = """{"token":"$expiredRaw","newPassword":"NewStrongPass123!"}"""
        }.andExpect {
            status { isBadRequest() }
        }

        // Valid token resets password, works for login, fails old password, and cannot be reused
        val validRaw = "valid-$suffix-token"
        passwordResetTokenRepository.save(
            PasswordResetToken(
                userId = user.id!!,
                tokenHash = sha256(validRaw),
                expiresAt = java.time.Instant.now().plusSeconds(1800)
            )
        )

        mockMvc.post("/api/auth/reset-password") {
            contentType = MediaType.APPLICATION_JSON
            content = """{"token":"$validRaw","newPassword":"NewStrongPass123!"}"""
        }.andExpect {
            status { isOk() }
        }

        // Reuse fails with 400
        mockMvc.post("/api/auth/reset-password") {
            contentType = MediaType.APPLICATION_JSON
            content = """{"token":"$validRaw","newPassword":"AnotherStrongPass123!"}"""
        }.andExpect {
            status { isBadRequest() }
        }

        // Old password fails; new password succeeds
        mockMvc.post("/api/auth/login") {
            contentType = MediaType.APPLICATION_JSON
            content = """{"email":"$email","password":"OldPass123!"}"""
        }.andExpect {
            status { isUnauthorized() }
        }

        mockMvc.post("/api/auth/login") {
            contentType = MediaType.APPLICATION_JSON
            content = """{"email":"$email","password":"NewStrongPass123!"}"""
        }.andExpect {
            status { isOk() }
            jsonPath("$.accessToken") { isNotEmpty() }
        }
    }

    @Test
    fun `excel import allows blank password and creates password setup token for imported users`() {
        val suffix = UUID.randomUUID().toString().take(6)
        val admin = userRepository.save(
            User(
                email = "adm_imp_$suffix@kiet.edu",
                passwordHash = passwordEncoder.encode("StrongPass123!"),
                fullName = "Import Admin",
                role = UserRole.ADMIN,
                status = UserStatus.ACTIVE
            )
        )
        val adminToken = jwtService.generateAccessToken(admin.id!!, admin.email, admin.role)

        val validEmail = "imp_stu_$suffix@kiet.edu"
        val shortPassEmail = "imp_bad_$suffix@kiet.edu"
        val csv = """
            fullName,email,username,password,rollNo,branch,section,year,semester
            Imported Student,$validEmail,imp_stu_$suffix,,2300290100999,CSE,A,3,5
            Bad Pass Student,$shortPassEmail,imp_bad_$suffix,123,2300290100998,CSE,A,3,5
        """.trimIndent()

        val file = MockMultipartFile(
            "file",
            "students.csv",
            "text/csv",
            csv.toByteArray(Charsets.UTF_8)
        )

        mockMvc.multipart("/api/admin/users/import") {
            header("Authorization", "Bearer $adminToken")
            param("role", "STUDENT")
            file(file)
        }.andExpect {
            status { isOk() }
            jsonPath("$.createdCount") { value(1) }
            jsonPath("$.skippedCount") { value(1) }
            jsonPath("$.inviteEmailsQueued") { value(0) }
        }

        val createdUser = userRepository.findByEmail(validEmail)!!
        assertEquals(UserStatus.ACTIVE, createdUser.status)
        val tokens = passwordResetTokenRepository.findByUserIdAndUsedAtIsNull(createdUser.id!!)
        assertEquals(1, tokens.size)
        assertTrue(tokens.first().expiresAt.isAfter(java.time.Instant.now().plusSeconds(23 * 3600L)))
        assertEquals(null, userRepository.findByEmail(shortPassEmail))
    }
}
