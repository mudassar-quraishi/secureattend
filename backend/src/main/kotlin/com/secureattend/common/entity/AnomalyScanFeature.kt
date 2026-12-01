package com.secureattend.common.entity

import jakarta.persistence.*
import java.time.Instant
import java.util.UUID

@Entity
@Table(name = "anomaly_scan_features")
data class AnomalyScanFeature(
    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    val id: UUID? = null,

    @Column(name = "scan_id", nullable = false)
    val scanId: UUID,

    @Column(name = "student_id", nullable = false)
    val studentId: UUID,

    @Column(name = "time_of_day", nullable = false)
    val timeOfDay: Double,

    @Column(name = "day_of_week", nullable = false)
    val dayOfWeek: Int,

    @Column(name = "location_lat", nullable = false)
    val locationLat: Double,

    @Column(name = "location_lon", nullable = false)
    val locationLon: Double,

    @Column(name = "face_similarity")
    val faceSimilarity: Double? = null,

    @Column(name = "anomaly_score")
    val anomalyScore: Double? = null,

    @Column(name = "created_at", nullable = false)
    val createdAt: Instant = Instant.now()
)
