package com.secureattend.config

import jakarta.annotation.PostConstruct
import org.slf4j.LoggerFactory
import org.springframework.context.annotation.Profile
import org.springframework.stereotype.Component

/**
 * Fails fast on production startup if critical secrets remain at dev defaults or are too weak.
 */
@Component
@Profile("prod")
class ProductionConfigValidator(
    private val props: SecureAttendProperties
) {
    private val log = LoggerFactory.getLogger(javaClass)

    companion object {
        private const val DEV_JWT = "dev-jwt-secret-change-in-production-min-32-chars!!"
        private const val DEV_QR = "dev-qr-hmac-secret-change-in-prod-min-32-chars!!"
        private const val DEV_ML_KEY = "dev-internal-ml-key-change-in-prod"
        private const val DEV_ADMIN_PASS = "Admin@1234"
    }

    @PostConstruct
    fun validate() {
        require(props.jwt.secret != DEV_JWT && props.jwt.secret.toByteArray().size >= 32) {
            "JWT_SECRET must be overridden with a unique secret of at least 32 bytes in production"
        }
        require(props.qr.hmacSecret != DEV_QR && props.qr.hmacSecret.toByteArray().size >= 32) {
            "QR_HMAC_SECRET must be overridden with a unique secret of at least 32 bytes in production"
        }
        require(props.jwt.secret != props.qr.hmacSecret) {
            "JWT_SECRET and QR_HMAC_SECRET must be distinct keys in production"
        }
        require(props.mlService.apiKey.isNotBlank() && props.mlService.apiKey != DEV_ML_KEY) {
            "ML_INTERNAL_API_KEY must be set to a strong secret in production"
        }
        if (props.admin.bootstrapPassword.isNotBlank()) {
            require(props.admin.bootstrapPassword != DEV_ADMIN_PASS && props.admin.bootstrapPassword.length >= 10) {
                "ADMIN_PASSWORD must not use the dev default and must be at least 10 characters in production"
            }
        }
        require(!props.bootstrap.seedSampleData) {
            "BOOTSTRAP_DEV_DATA must be false in production"
        }
        log.info("Production security configuration validated successfully")
    }
}
