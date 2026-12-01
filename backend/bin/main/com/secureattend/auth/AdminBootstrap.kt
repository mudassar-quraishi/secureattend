package com.secureattend.auth

import com.secureattend.common.entity.Course
import com.secureattend.common.entity.CourseEnrollment
import com.secureattend.common.entity.CourseEnrollmentId
import com.secureattend.common.entity.User
import com.secureattend.common.entity.UserRole
import com.secureattend.common.entity.UserStatus
import com.secureattend.common.repository.CourseEnrollmentRepository
import com.secureattend.common.repository.CourseRepository
import com.secureattend.common.repository.UserRepository
import com.secureattend.config.SecureAttendProperties
import org.slf4j.LoggerFactory
import org.springframework.boot.ApplicationArguments
import org.springframework.boot.ApplicationRunner
import org.springframework.data.domain.PageRequest
import org.springframework.security.crypto.password.PasswordEncoder
import org.springframework.stereotype.Component
import java.time.Instant

/**
 * Bootstraps initial admin account from configuration when missing,
 * and optionally seeds sample dev/demo records only when bootstrap.seedSampleData=true.
 */
@Component
class AdminBootstrap(
    private val props: SecureAttendProperties,
    private val userRepository: UserRepository,
    private val courseRepository: CourseRepository,
    private val courseEnrollmentRepository: CourseEnrollmentRepository,
    private val passwordEncoder: PasswordEncoder
) : ApplicationRunner {

    private val log = LoggerFactory.getLogger(javaClass)

    override fun run(args: ApplicationArguments?) {
        val adminEmail = props.admin.bootstrapEmail.trim().lowercase()
        val adminPassword = props.admin.bootstrapPassword

        var primaryAdmin: User? = null
        if (adminEmail.isNotBlank() && adminPassword.isNotBlank()) {
            val existing = userRepository.findByEmail(adminEmail)
            primaryAdmin = if (existing == null) {
                val created = userRepository.save(
                    User(
                        email = adminEmail,
                        passwordHash = passwordEncoder.encode(adminPassword),
                        fullName = "System Admin",
                        role = UserRole.ADMIN,
                        status = UserStatus.ACTIVE
                    )
                )
                log.info("Bootstrap admin created: {} ({})", created.email, created.id)
                created
            } else {
                existing
            }
        } else {
            log.info("Skipping bootstrap admin creation (ADMIN_EMAIL / ADMIN_PASSWORD not set)")
        }

        if (!props.bootstrap.seedSampleData) {
            return
        }

        val adminId = primaryAdmin?.id ?: return

        val facultyUsers = listOf(
            "faculty@secureattend.com" to "Dr. Faculty",
            "bcgod@gmail.com" to "Faculty Instructor"
        )
        for ((email, name) in facultyUsers) {
            if (!userRepository.existsByEmail(email)) {
                val faculty = userRepository.save(
                    User(
                        email = email,
                        passwordHash = passwordEncoder.encode("Faculty@1234"),
                        fullName = name,
                        role = UserRole.FACULTY,
                        status = UserStatus.ACTIVE
                    )
                )
                log.info("Dev seed faculty created: {} ({})", faculty.email, faculty.id)
            }
        }

        val course = if (!courseRepository.existsByCode("100")) {
            val c = courseRepository.save(
                Course(
                    code = "100",
                    name = "ADA",
                    createdBy = adminId
                )
            )
            log.info("Dev seed course created: {} - {} ({})", c.code, c.name, c.id)
            c
        } else {
            courseRepository.search("100", PageRequest.of(0, 1)).content.firstOrNull()
        }

        val studentUsers = listOf(
            "student@secureattend.com" to "Sample Student",
            "rijuljain75@gmail.com" to "Rijul Jain"
        )
        for ((email, name) in studentUsers) {
            val student = userRepository.findByEmail(email)
            val activeStudent = if (student == null) {
                userRepository.save(
                    User(
                        email = email,
                        passwordHash = passwordEncoder.encode("Student@1234"),
                        fullName = name,
                        role = UserRole.STUDENT,
                        status = UserStatus.ACTIVE
                    )
                )
            } else if (student.role != UserRole.STUDENT) {
                val demoted = student.copy(role = UserRole.STUDENT, updatedAt = Instant.now())
                userRepository.save(demoted)
            } else {
                student
            }

            if (course?.id != null && activeStudent.id != null) {
                val enrollmentId = CourseEnrollmentId(studentId = activeStudent.id, courseId = course.id)
                if (!courseEnrollmentRepository.existsById(enrollmentId)) {
                    courseEnrollmentRepository.save(CourseEnrollment(id = enrollmentId))
                }
            }
        }
    }
}
