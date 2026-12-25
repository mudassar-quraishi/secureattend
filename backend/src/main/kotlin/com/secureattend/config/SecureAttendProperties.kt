package com.secureattend.config

import org.springframework.boot.context.properties.ConfigurationProperties

@ConfigurationProperties(prefix = "secureattend")
data class SecureAttendProperties(
    val jwt: JwtProperties = JwtProperties(),
    val qr: QrProperties = QrProperties(),
    val mlService: MlServiceProperties = MlServiceProperties(),
    val geofence: GeofenceProperties = GeofenceProperties(),
    val face: FaceProperties = FaceProperties(),
    val anomaly: AnomalyProperties = AnomalyProperties(),
    val admin: AdminProperties = AdminProperties(),
    val cors: CorsProperties = CorsProperties(),
    val auth: AuthProperties = AuthProperties(),
    val bootstrap: BootstrapProperties = BootstrapProperties(),
    val enrollment: EnrollmentProperties = EnrollmentProperties(),
    val storage: StorageProperties = StorageProperties(),
    val email: EmailProperties = EmailProperties()
)

data class JwtProperties(
    val secret: String = "dev-jwt-secret-change-in-production-min-32-chars!!",
    val accessTokenExpiryMinutes: Long = 15,
    val refreshTokenExpiryDays: Long = 7
)

data class QrProperties(
    val hmacSecret: String = "dev-qr-hmac-secret-change-in-prod-min-32-chars!!",
    val defaultRotationSeconds: Int = 10
)

data class MlServiceProperties(
    val baseUrl: String = "http://localhost:8000",
    val timeoutSeconds: Long = 20,
    val apiKey: String = "dev-internal-ml-key-change-in-prod"
)

data class GeofenceProperties(
    val maxRadiusMeters: Int = 1000
)

data class FaceProperties(
    val similarityThreshold: Double = 0.55
)

data class AnomalyProperties(
    val flagThreshold: Double = 0.7,
    val timezone: String = "Asia/Kolkata"
)

data class AdminProperties(
    val bootstrapEmail: String = "",
    val bootstrapPassword: String = ""
)

data class CorsProperties(
    val allowedOrigins: String = "http://localhost:3000,http://127.0.0.1:3000"
) {
    fun originList(): List<String> =
        allowedOrigins.split(",")
            .map { it.trim() }
            .filter { it.isNotEmpty() }
}

data class AuthProperties(
    val allowedEmailDomains: String = "@kiet.edu"
) {
    fun domainList(): List<String> =
        allowedEmailDomains.split(",")
            .map { it.trim().lowercase() }
            .filter { it.isNotEmpty() }
}

data class BootstrapProperties(
    val seedSampleData: Boolean = true
)

data class EnrollmentProperties(
    val allowSelfDeviceReplace: Boolean = false
)

data class StorageProperties(
    val saveReviewPhotos: Boolean = true
)

data class EmailProperties(
    val enabled: Boolean = true,
    val resendApiKey: String = "",
    val from: String = "KIET SecureAttend <noreply@secureattend.mudassar.cv>",
    val portalUrl: String = "https://secureattend.mudassar.cv",
    val apiBaseUrl: String = "https://api.resend.com",
    val timeoutSeconds: Long = 10,
    val resetTokenExpiryMinutes: Long = 30,
    val inviteTokenExpiryHours: Long = 24
)
