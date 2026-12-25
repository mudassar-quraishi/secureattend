package com.secureattend.common.entity

import jakarta.persistence.*
import java.time.Instant
import java.util.UUID

enum class ProfileChangeStatus {
    PENDING, APPROVED, REJECTED, CANCELLED
}

@Entity
@Table(name = "profile_change_requests")
data class ProfileChangeRequest(
    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    val id: UUID? = null,

    @Column(name = "user_id", nullable = false)
    val userId: UUID,

    @Enumerated(EnumType.STRING)
    @Column(name = "target_role", nullable = false, length = 20)
    val targetRole: UserRole,

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    var status: ProfileChangeStatus = ProfileChangeStatus.PENDING,

    @Column(name = "full_name", nullable = true)
    var fullName: String? = null,

    @Column(nullable = true)
    var username: String? = null,

    @Column(name = "father_name", nullable = true)
    var fatherName: String? = null,

    @Column(nullable = true)
    var branch: String? = null,

    @Column(nullable = true)
    var section: String? = null,

    @Column(name = "roll_no", nullable = true)
    var rollNo: String? = null,

    @Column(name = "employee_id", nullable = true)
    var employeeId: String? = null,

    @Column(name = "study_year", nullable = true)
    var year: Int? = null,

    @Column(nullable = true)
    var semester: Int? = null,

    @Column(name = "has_photo_change", nullable = false)
    var hasPhotoChange: Boolean = false,

    @Column(name = "remove_photo", nullable = false)
    var removePhoto: Boolean = false,

    @Column(name = "reviewed_by", nullable = true)
    var reviewedBy: UUID? = null,

    @Column(name = "reviewed_at", nullable = true)
    var reviewedAt: Instant? = null,

    @Column(name = "review_note", nullable = true, length = 500)
    var reviewNote: String? = null,

    @Column(name = "created_at", nullable = false)
    val createdAt: Instant = Instant.now(),

    @Column(name = "updated_at", nullable = false)
    var updatedAt: Instant = Instant.now()
)
