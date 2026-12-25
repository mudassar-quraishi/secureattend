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
import org.springframework.security.crypto.password.PasswordEncoder
import org.springframework.stereotype.Component
import java.time.Instant

private data class SeedFacultySpec(
    val email: String,
    val username: String,
    val fullName: String,
    val branch: String,
    val employeeId: String
)

private data class SeedCourseSpec(
    val code: String,
    val name: String,
    val branch: String,
    val year: Int,
    val semester: Int,
    val section: String,
    val courseType: String,
    val credits: Int,
    val facultyEmail: String
)

private data class SeedStudentSpec(
    val email: String,
    val username: String,
    val fullName: String,
    val rollNo: String,
    val branch: String,
    val section: String,
    val year: Int,
    val semester: Int
)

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

        val facultySpecs = listOf(
            SeedFacultySpec(
                email = "faculty@secureattend.com",
                username = "drfaculty",
                fullName = "Dr. Faculty",
                branch = "CSE",
                employeeId = "EMP-1001"
            ),
            SeedFacultySpec(
                email = "bcgod@gmail.com",
                username = "facultyinstructor",
                fullName = "Faculty Instructor",
                branch = "CSE",
                employeeId = "EMP-1002"
            ),
            SeedFacultySpec(
                email = "anita.sharma@kiet.edu",
                username = "anitasharma",
                fullName = "Prof. Anita Sharma",
                branch = "CSE",
                employeeId = "EMP-1003"
            )
        )

        val facultyByEmail = mutableMapOf<String, User>()
        for (spec in facultySpecs) {
            val existing = userRepository.findByEmail(spec.email)
            val saved = if (existing == null) {
                val created = userRepository.save(
                    User(
                        email = spec.email,
                        username = if (!userRepository.existsByUsername(spec.username)) spec.username else null,
                        passwordHash = passwordEncoder.encode("Faculty@1234"),
                        fullName = spec.fullName,
                        role = UserRole.FACULTY,
                        status = UserStatus.ACTIVE,
                        branch = spec.branch,
                        employeeId = if (!userRepository.existsByEmployeeIdIgnoreCase(spec.employeeId)) spec.employeeId else null
                    )
                )
                log.info("Dev seed faculty created: {} ({})", created.email, created.id)
                created
            } else {
                var dirty = false
                if (existing.branch.isNullOrBlank()) {
                    existing.branch = spec.branch
                    dirty = true
                }
                if (existing.username.isNullOrBlank() && !userRepository.existsByUsername(spec.username)) {
                    existing.username = spec.username
                    dirty = true
                }
                if (existing.employeeId.isNullOrBlank() && !userRepository.existsByEmployeeIdIgnoreCase(spec.employeeId)) {
                    existing.employeeId = spec.employeeId
                    dirty = true
                }
                if (dirty) {
                    existing.updatedAt = Instant.now()
                    userRepository.save(existing)
                } else {
                    existing
                }
            }
            facultyByEmail[spec.email] = saved
        }

        val courseSpecs = listOf(
            SeedCourseSpec(
                code = "100",
                name = "ADA",
                branch = "CSE",
                year = 3,
                semester = 5,
                section = "A",
                courseType = "CORE",
                credits = 4,
                facultyEmail = "faculty@secureattend.com"
            ),
            SeedCourseSpec(
                code = "KCS-602",
                name = "Web Development",
                branch = "CSE",
                year = 3,
                semester = 6,
                section = "A",
                courseType = "CORE",
                credits = 4,
                facultyEmail = "bcgod@gmail.com"
            ),
            SeedCourseSpec(
                code = "KCS-801",
                name = "Major Project",
                branch = "CSE",
                year = 4,
                semester = 8,
                section = "A",
                courseType = "PROJECT",
                credits = 6,
                facultyEmail = "anita.sharma@kiet.edu"
            )
        )

        val seededCourses = mutableListOf<Course>()
        for (spec in courseSpecs) {
            val facultyId = facultyByEmail[spec.facultyEmail]?.id
            val existing = courseRepository.findByCode(spec.code)
            val savedCourse = if (existing == null) {
                val created = courseRepository.save(
                    Course(
                        code = spec.code,
                        name = spec.name,
                        branch = spec.branch,
                        year = spec.year,
                        semester = spec.semester,
                        section = spec.section,
                        facultyId = facultyId,
                        academicSession = "2024-2025",
                        courseType = spec.courseType,
                        credits = spec.credits,
                        isActive = true,
                        createdBy = adminId
                    )
                )
                log.info("Dev seed course created: {} - {} ({})", created.code, created.name, created.id)
                created
            } else {
                var dirty = false
                if (existing.facultyId == null && facultyId != null) {
                    existing.facultyId = facultyId
                    dirty = true
                }
                if (existing.branch.isNullOrBlank()) {
                    existing.branch = spec.branch
                    dirty = true
                }
                if (existing.year == null) {
                    existing.year = spec.year
                    dirty = true
                }
                if (existing.semester == null) {
                    existing.semester = spec.semester
                    dirty = true
                }
                if (existing.section.isNullOrBlank()) {
                    existing.section = spec.section
                    dirty = true
                }
                if (existing.academicSession.isNullOrBlank()) {
                    existing.academicSession = "2024-2025"
                    dirty = true
                }
                if (existing.courseType.isNullOrBlank()) {
                    existing.courseType = spec.courseType
                    dirty = true
                }
                if (existing.credits == null) {
                    existing.credits = spec.credits
                    dirty = true
                }
                if (dirty) {
                    existing.updatedAt = Instant.now()
                    courseRepository.save(existing)
                } else {
                    existing
                }
            }
            seededCourses.add(savedCourse)
        }

        val studentSpecs = listOf(
            SeedStudentSpec(
                email = "student@secureattend.com",
                username = "samplestudent",
                fullName = "Sample Student",
                rollNo = "2200290100001",
                branch = "CSE",
                section = "A",
                year = 3,
                semester = 6
            ),
            SeedStudentSpec(
                email = "rijuljain75@gmail.com",
                username = "rijuljain",
                fullName = "Rijul Jain",
                rollNo = "2200290100002",
                branch = "CSE",
                section = "A",
                year = 3,
                semester = 6
            ),
            SeedStudentSpec(
                email = "aarav.verma@kiet.edu",
                username = "aaravverma",
                fullName = "Aarav Verma",
                rollNo = "2200290100003",
                branch = "CSE",
                section = "A",
                year = 3,
                semester = 6
            ),
            SeedStudentSpec(
                email = "priya.singh@kiet.edu",
                username = "priyasingh",
                fullName = "Priya Singh",
                rollNo = "2200290100004",
                branch = "CSE",
                section = "B",
                year = 3,
                semester = 6
            ),
            SeedStudentSpec(
                email = "rohan.sharma@kiet.edu",
                username = "rohansharma",
                fullName = "Rohan Sharma",
                rollNo = "2200290100005",
                branch = "CSE",
                section = "B",
                year = 3,
                semester = 6
            )
        )

        for (spec in studentSpecs) {
            val existing = userRepository.findByEmail(spec.email)
            val activeStudent = if (existing == null) {
                val created = userRepository.save(
                    User(
                        email = spec.email,
                        username = if (!userRepository.existsByUsername(spec.username)) spec.username else null,
                        passwordHash = passwordEncoder.encode("Student@1234"),
                        fullName = spec.fullName,
                        role = UserRole.STUDENT,
                        status = UserStatus.ACTIVE,
                        branch = spec.branch,
                        section = spec.section,
                        rollNo = spec.rollNo,
                        year = spec.year,
                        semester = spec.semester
                    )
                )
                log.info("Dev seed student created: {} ({})", created.email, created.id)
                created
            } else {
                val normalized = if (existing.role != UserRole.STUDENT) {
                    existing.copy(role = UserRole.STUDENT, updatedAt = Instant.now())
                } else {
                    existing
                }
                var dirty = normalized !== existing
                if (normalized.branch.isNullOrBlank()) {
                    normalized.branch = spec.branch
                    dirty = true
                }
                if (normalized.section.isNullOrBlank()) {
                    normalized.section = spec.section
                    dirty = true
                }
                if (normalized.rollNo.isNullOrBlank()) {
                    normalized.rollNo = spec.rollNo
                    dirty = true
                }
                if (normalized.year == null) {
                    normalized.year = spec.year
                    dirty = true
                }
                if (normalized.semester == null) {
                    normalized.semester = spec.semester
                    dirty = true
                }
                if (normalized.username.isNullOrBlank() && !userRepository.existsByUsername(spec.username)) {
                    normalized.username = spec.username
                    dirty = true
                }
                if (dirty) {
                    normalized.updatedAt = Instant.now()
                    userRepository.save(normalized)
                } else {
                    normalized
                }
            }

            val studentId = activeStudent.id ?: continue
            for (course in seededCourses) {
                val courseId = course.id ?: continue
                val enrollmentId = CourseEnrollmentId(studentId = studentId, courseId = courseId)
                if (!courseEnrollmentRepository.existsById(enrollmentId)) {
                    courseEnrollmentRepository.save(CourseEnrollment(id = enrollmentId))
                }
            }
        }
    }
}
