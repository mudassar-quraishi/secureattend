package com.secureattend.common.repository

import com.secureattend.common.entity.*
import org.springframework.data.domain.Page
import org.springframework.data.domain.Pageable
import org.springframework.data.jpa.repository.JpaRepository
import org.springframework.data.jpa.repository.JpaSpecificationExecutor
import org.springframework.data.jpa.repository.Query
import org.springframework.data.repository.query.Param
import org.springframework.stereotype.Repository
import java.time.Instant
import java.util.UUID

@Repository
interface UserRepository : JpaRepository<User, UUID>, JpaSpecificationExecutor<User> {
    fun findByEmail(email: String): User?
    fun existsByEmail(email: String): Boolean
    fun findByUsername(username: String): User?
    fun existsByUsername(username: String): Boolean
    fun findByEmployeeIdIgnoreCase(employeeId: String): User?
    fun existsByEmployeeIdIgnoreCase(employeeId: String): Boolean
    fun countByRole(role: UserRole): Long
    fun countByStatus(status: UserStatus): Long
    fun findByRole(role: UserRole, pageable: Pageable): Page<User>
    fun findByStatus(status: UserStatus, pageable: Pageable): Page<User>
    fun findByRole(role: UserRole): List<User>
    fun findByRoleAndStatus(role: UserRole, status: UserStatus): List<User>
    fun findByRoleAndStatusAndBranch(role: UserRole, status: UserStatus, branch: String): List<User>

    @Query("SELECT u FROM User u WHERE u.role = :role AND (LOWER(u.fullName) LIKE LOWER(CONCAT('%', :search, '%')) OR LOWER(u.email) LIKE LOWER(CONCAT('%', :search, '%')))")
    fun searchByRoleAndNameOrEmail(@Param("role") role: UserRole, @Param("search") search: String, pageable: Pageable): Page<User>
}

@Repository
interface CourseRepository : JpaRepository<Course, UUID>, JpaSpecificationExecutor<Course> {
    fun findByCode(code: String): Course?
    fun existsByCode(code: String): Boolean
    fun countByIsActiveTrue(): Long
    fun findByFacultyIdAndIsActiveTrue(facultyId: UUID): List<Course>
    fun existsByCreatedBy(createdBy: UUID): Boolean

    @Query("SELECT c FROM Course c WHERE LOWER(c.code) LIKE LOWER(CONCAT('%', :search, '%')) OR LOWER(c.name) LIKE LOWER(CONCAT('%', :search, '%'))")
    fun search(@Param("search") search: String, pageable: Pageable): Page<Course>
}

@Repository
interface CourseEnrollmentRepository : JpaRepository<CourseEnrollment, CourseEnrollmentId> {
    fun findByIdCourseId(courseId: UUID): List<CourseEnrollment>
    fun findByIdCourseIdIn(courseIds: Collection<UUID>): List<CourseEnrollment>
    fun findByIdStudentId(studentId: UUID): List<CourseEnrollment>
    fun existsByIdStudentIdAndIdCourseId(studentId: UUID, courseId: UUID): Boolean
    fun countByIdCourseId(courseId: UUID): Long

    @Query("""
        SELECT COUNT(DISTINCT e.id.studentId)
        FROM CourseEnrollment e
        JOIN User u ON u.id = e.id.studentId
        WHERE e.id.courseId = :courseId
          AND u.role = com.secureattend.common.entity.UserRole.STUDENT
    """)
    fun countEnrolledStudentsByCourseId(@Param("courseId") courseId: UUID): Long
}

@Repository
interface DeviceRegistrationRepository : JpaRepository<DeviceRegistration, UUID> {
    fun findByStudentIdAndIsActiveTrue(studentId: UUID): DeviceRegistration?
    fun findAllByStudentId(studentId: UUID): List<DeviceRegistration>
    fun existsByStudentIdAndIsActiveTrue(studentId: UUID): Boolean
}

@Repository
interface FaceEmbeddingRepository : JpaRepository<FaceEmbedding, UUID> {
    fun findByStudentId(studentId: UUID): FaceEmbedding?
    fun existsByStudentId(studentId: UUID): Boolean
}

@Repository
interface FacePhotoRepository : JpaRepository<FacePhoto, UUID> {
    fun findByPhotoTypeAndReferenceId(photoType: FacePhotoType, referenceId: UUID): FacePhoto?
    fun deleteByPhotoTypeAndReferenceId(photoType: FacePhotoType, referenceId: UUID)
}

@Repository
interface AnomalyScanFeatureRepository : JpaRepository<AnomalyScanFeature, UUID> {
    fun findTop50ByStudentIdOrderByCreatedAtDesc(studentId: UUID): List<AnomalyScanFeature>

    @Query("""
        SELECT f FROM AnomalyScanFeature f
        JOIN Scan s ON f.scanId = s.id
        WHERE f.studentId = :studentId
          AND s.finalStatus = com.secureattend.common.entity.ScanStatus.PRESENT
        ORDER BY f.createdAt DESC
    """)
    fun findRecentVerifiedFeatures(@Param("studentId") studentId: UUID, pageable: Pageable): List<AnomalyScanFeature>

    fun deleteByStudentId(studentId: UUID)
}

@Repository
interface SessionRepository : JpaRepository<Session, UUID> {
    fun findByStatus(status: SessionStatus): List<Session>
    fun countByStatus(status: SessionStatus): Long
    fun existsByFacultyId(facultyId: UUID): Boolean
    fun existsByCourseId(courseId: UUID): Boolean
    fun findByCourseIdAndStatus(courseId: UUID, status: SessionStatus): Session?
    fun findByCourseIdOrderByStartedAtAsc(courseId: UUID): List<Session>
    fun findByCourseIdIn(courseIds: Collection<UUID>): List<Session>
    fun findByCourseIdInAndStatus(courseIds: Collection<UUID>, status: SessionStatus): List<Session>
    fun findByFacultyId(facultyId: UUID, pageable: Pageable): Page<Session>
    fun findByFacultyIdAndStatus(facultyId: UUID, status: SessionStatus, pageable: Pageable): Page<Session>
    fun findByFacultyIdAndCourseId(facultyId: UUID, courseId: UUID, pageable: Pageable): Page<Session>
    fun findByFacultyIdAndCourseIdAndStatus(facultyId: UUID, courseId: UUID, status: SessionStatus, pageable: Pageable): Page<Session>
    fun findByCourseId(courseId: UUID, pageable: Pageable): Page<Session>
    fun findByCourseIdAndStatus(courseId: UUID, status: SessionStatus, pageable: Pageable): Page<Session>
    fun findByStatus(status: SessionStatus, pageable: Pageable): Page<Session>
}

@Repository
interface ScanRepository : JpaRepository<Scan, UUID> {
    fun findBySessionId(sessionId: UUID, pageable: Pageable): Page<Scan>
    fun findBySessionIdAndFinalStatus(sessionId: UUID, status: ScanStatus, pageable: Pageable): Page<Scan>
    fun findBySessionIdIn(sessionIds: Collection<UUID>): List<Scan>
    fun findBySubmittedAtAfter(since: Instant): List<Scan>
    fun findByStudentId(studentId: UUID): List<Scan>

    @Query("SELECT s FROM Scan s WHERE s.sessionId = :sessionId AND s.studentId = :studentId AND s.finalStatus IN ('PRESENT', 'FLAGGED')")
    fun findAcceptedScan(@Param("sessionId") sessionId: UUID, @Param("studentId") studentId: UUID): Scan?

    @Query("SELECT COUNT(s) FROM Scan s WHERE s.sessionId = :sessionId AND s.finalStatus = 'PRESENT'")
    fun countPresent(@Param("sessionId") sessionId: UUID): Long

    @Query("SELECT COUNT(s) FROM Scan s WHERE s.sessionId = :sessionId AND s.finalStatus = 'FLAGGED'")
    fun countFlagged(@Param("sessionId") sessionId: UUID): Long

    @Query("SELECT COUNT(s) FROM Scan s WHERE s.sessionId = :sessionId AND s.finalStatus = 'REJECTED'")
    fun countRejected(@Param("sessionId") sessionId: UUID): Long

    @Query("SELECT COUNT(s) FROM Scan s WHERE s.sessionId = :sessionId")
    fun countTotal(@Param("sessionId") sessionId: UUID): Long
}

@Repository
interface ScanLayerResultRepository : JpaRepository<ScanLayerResult, UUID> {
    fun findByScanId(scanId: UUID): List<ScanLayerResult>
}

@Repository
interface ReviewQueueRepository : JpaRepository<ReviewQueueEntry, UUID> {
    fun findByScanId(scanId: UUID): ReviewQueueEntry?
    fun findByReviewedBy(reviewedBy: UUID): List<ReviewQueueEntry>
    fun countByReviewDecisionIsNull(): Long

    @Query("SELECT r FROM ReviewQueueEntry r WHERE r.reviewDecision IS NULL ORDER BY r.flaggedAt DESC")
    fun findPending(pageable: Pageable): Page<ReviewQueueEntry>

    @Query("SELECT r FROM ReviewQueueEntry r JOIN Scan s ON r.scanId = s.id WHERE s.sessionId = :sessionId AND r.reviewDecision IS NULL ORDER BY r.flaggedAt DESC")
    fun findPendingBySession(@Param("sessionId") sessionId: UUID, pageable: Pageable): Page<ReviewQueueEntry>

    @Query("""
        SELECT r FROM ReviewQueueEntry r
        JOIN Scan s ON r.scanId = s.id
        JOIN Session sess ON s.sessionId = sess.id
        JOIN Course c ON sess.courseId = c.id
        WHERE r.reviewDecision IS NULL
          AND (sess.facultyId = :facultyId OR c.facultyId = :facultyId)
        ORDER BY r.flaggedAt DESC
    """)
    fun findPendingForFaculty(
        @Param("facultyId") facultyId: UUID,
        pageable: Pageable
    ): Page<ReviewQueueEntry>

    @Query("""
        SELECT r FROM ReviewQueueEntry r
        JOIN Scan s ON r.scanId = s.id
        JOIN Session sess ON s.sessionId = sess.id
        JOIN Course c ON sess.courseId = c.id
        WHERE r.reviewDecision IS NULL
          AND (sess.facultyId = :facultyId OR c.facultyId = :facultyId)
          AND s.sessionId = :sessionId
        ORDER BY r.flaggedAt DESC
    """)
    fun findPendingForFacultyAndSession(
        @Param("facultyId") facultyId: UUID,
        @Param("sessionId") sessionId: UUID,
        pageable: Pageable
    ): Page<ReviewQueueEntry>
}

@Repository
interface ProfileChangeRequestRepository : JpaRepository<ProfileChangeRequest, UUID> {
    fun findByUserIdOrderByCreatedAtDesc(userId: UUID): List<ProfileChangeRequest>
    fun findFirstByUserIdAndStatusOrderByCreatedAtDesc(userId: UUID, status: ProfileChangeStatus): ProfileChangeRequest?
    fun findByStatusOrderByCreatedAtAsc(status: ProfileChangeStatus): List<ProfileChangeRequest>
    fun findByStatusAndTargetRoleOrderByCreatedAtAsc(status: ProfileChangeStatus, targetRole: UserRole): List<ProfileChangeRequest>
    fun findByStatusAndTargetRoleAndUserIdInOrderByCreatedAtAsc(
        status: ProfileChangeStatus,
        targetRole: UserRole,
        userIds: Collection<UUID>
    ): List<ProfileChangeRequest>
}

@Repository
interface PasswordResetTokenRepository : JpaRepository<PasswordResetToken, UUID> {
    fun findByTokenHash(tokenHash: String): PasswordResetToken?
    fun findByUserIdAndUsedAtIsNull(userId: UUID): List<PasswordResetToken>
    fun deleteByUserId(userId: UUID)
}
