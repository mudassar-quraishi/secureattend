package com.secureattend.common.entity

import jakarta.persistence.*
import java.time.Instant
import java.util.UUID

enum class FacePhotoType {
    ENROLLED,
    SCAN,
    PROFILE,
    PROFILE_PENDING
}

@Entity
@Table(
    name = "face_photos",
    uniqueConstraints = [
        UniqueConstraint(name = "uq_face_photos_type_ref", columnNames = ["photo_type", "reference_id"])
    ]
)
data class FacePhoto(
    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    val id: UUID? = null,

    @Enumerated(EnumType.STRING)
    @Column(name = "photo_type", nullable = false, length = 20)
    val photoType: FacePhotoType,

    @Column(name = "reference_id", nullable = false)
    val referenceId: UUID,

    @Column(name = "content_type", nullable = false, length = 50)
    var contentType: String = "image/jpeg",

    @Column(name = "image_bytes", nullable = false, columnDefinition = "bytea")
    var imageBytes: ByteArray,

    @Column(name = "created_at", nullable = false)
    val createdAt: Instant = Instant.now(),

    @Column(name = "updated_at", nullable = false)
    var updatedAt: Instant = Instant.now()
) {
    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other !is FacePhoto) return false
        return id == other.id && photoType == other.photoType && referenceId == other.referenceId
    }

    override fun hashCode(): Int = id?.hashCode() ?: 0
}
