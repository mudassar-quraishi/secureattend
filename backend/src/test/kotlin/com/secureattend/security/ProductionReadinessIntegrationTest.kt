package com.secureattend.security

import com.secureattend.auth.JwtService
import com.secureattend.common.entity.Course
import com.secureattend.common.entity.CourseEnrollment
import com.secureattend.common.entity.CourseEnrollmentId
import com.secureattend.common.entity.DeviceRegistration
import com.secureattend.common.entity.User
import com.secureattend.common.entity.UserRole
import com.secureattend.common.entity.UserStatus
import com.secureattend.common.repository.CourseEnrollmentRepository
import com.secureattend.common.repository.CourseRepository
import com.secureattend.common.repository.DeviceRegistrationRepository
import com.secureattend.common.repository.ProfileChangeRequestRepository
import com.secureattend.common.repository.UserRepository
import com.secureattend.config.*
import org.junit.jupiter.api.Assertions.assertDoesNotThrow
import org.junit.jupiter.api.Assertions.assertThrows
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
}
