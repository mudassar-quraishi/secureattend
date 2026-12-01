package com.secureattend.security

import com.secureattend.auth.JwtService
import com.secureattend.common.entity.User
import com.secureattend.common.entity.UserRole
import com.secureattend.common.entity.UserStatus
import com.secureattend.common.repository.UserRepository
import com.secureattend.config.*
import org.junit.jupiter.api.Assertions.assertDoesNotThrow
import org.junit.jupiter.api.Assertions.assertThrows
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.http.MediaType
import org.springframework.security.crypto.password.PasswordEncoder
import org.springframework.test.context.TestPropertySource
import org.springframework.test.web.servlet.MockMvc
import org.springframework.test.web.servlet.get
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
}
