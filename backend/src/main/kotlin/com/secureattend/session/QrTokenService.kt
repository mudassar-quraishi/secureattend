package com.secureattend.session

import com.secureattend.common.entity.Session
import com.secureattend.common.entity.SessionStatus
import com.secureattend.common.repository.SessionRepository
import com.secureattend.config.SecureAttendProperties
import io.jsonwebtoken.Jwts
import io.jsonwebtoken.security.Keys
import org.slf4j.LoggerFactory
import org.springframework.messaging.simp.SimpMessagingTemplate
import org.springframework.scheduling.annotation.Scheduled
import org.springframework.stereotype.Service
import java.security.SecureRandom
import java.time.Instant
import java.util.*
import java.util.concurrent.ConcurrentHashMap
import javax.crypto.SecretKey

/**
 * FR-5: Generates cryptographically signed QR tokens on a fixed rotation interval.
 * FR-6: Broadcasts tokens via WebSocket/STOMP to Display Mode clients.
 * NFR-3: Tokens are HMAC-signed; reject if expired, replayed, or tampered.
 */
@Service
class QrTokenService(
    private val props: SecureAttendProperties,
    private val messagingTemplate: SimpMessagingTemplate,
    private val sessionRepository: SessionRepository
) {
    private val log = LoggerFactory.getLogger(javaClass)
    private val random = SecureRandom()
    private val qrIdAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789" // No ambiguous 0/O/1/I

    private val hmacKey: SecretKey by lazy {
        Keys.hmacShaKeyFor(props.qr.hmacSecret.toByteArray())
    }

    data class QrTokenInfo(
        val token: String,
        val qrId: String,
        val rotationSeconds: Int,
        val expiresAt: Long,
        val sequenceNumber: Long
    )

    private data class ActiveQrCodeEntry(
        val sessionId: UUID,
        val token: String,
        val expiresAt: Instant
    )

    // Active session rotations: sessionId → rotation state
    data class RotationState(
        @Volatile var rotationSeconds: Int,
        var sequenceNumber: Long = 0,
        var currentToken: String = "",
        var currentQrId: String = "",
        var tokenGeneratedAt: Long = 0,
        var tokenExpiresAt: Long = 0
    )
    private val activeRotations = ConcurrentHashMap<UUID, RotationState>()
    // Short human-readable QR ID lookup: normalizedCode (no hyphen) → signed JWT + expiry
    private val activeQrCodes = ConcurrentHashMap<String, ActiveQrCodeEntry>()

    // Consumed tokens for replay protection: sessionId → set of (nonce, studentId)
    val consumedTokens = ConcurrentHashMap<UUID, MutableSet<String>>()

    fun startRotation(session: Session) {
        val state = RotationState(session.qrRotationSeconds)
        activeRotations[session.id!!] = state
        consumedTokens[session.id] = ConcurrentHashMap.newKeySet()
        log.info("QR rotation started for session {} (every {}s)", session.id, session.qrRotationSeconds)
    }

    fun stopRotation(sessionId: UUID) {
        activeRotations.remove(sessionId)
        consumedTokens.remove(sessionId)
        activeQrCodes.entries.removeIf { it.value.sessionId == sessionId }
        log.info("QR rotation stopped for session {}", sessionId)
    }

    /**
     * Update the QR rotation interval for an active session in place.
     * Preserves consumedTokens and currently valid tokens/QR IDs so students who already
     * marked attendance or are mid-scan are not disrupted.
     */
    fun updateRotationInterval(sessionId: UUID, newRotationSeconds: Int) {
        val state = activeRotations[sessionId] ?: return
        state.rotationSeconds = newRotationSeconds
        log.info("QR rotation interval updated for session {} to {}s", sessionId, newRotationSeconds)
    }

    private fun normalizeQrId(raw: String): String =
        raw.trim().uppercase().replace("-", "").replace(" ", "")

    private fun generateUniqueQrId(): String {
        var normalized: String
        do {
            val chars = CharArray(8) { qrIdAlphabet[random.nextInt(qrIdAlphabet.length)] }
            normalized = String(chars)
        } while (activeQrCodes.containsKey(normalized))
        return "${normalized.substring(0, 4)}-${normalized.substring(4, 8)}"
    }

    private fun pruneExpiredQrCodes(now: Instant = Instant.now()) {
        activeQrCodes.entries.removeIf { !now.isBefore(it.value.expiresAt) }
    }

    /**
     * Generate an HMAC-signed QR token and paired rotating short QR ID for a session.
     */
    fun generateQrToken(sessionId: UUID): QrTokenInfo? {
        val rotationState = activeRotations[sessionId] ?: return null
        val nonce = ByteArray(8).also { random.nextBytes(it) }.joinToString("") { "%02x".format(it) }
        val now = Instant.now()
        val expiresAt = now.plusSeconds(rotationState.rotationSeconds.toLong() + 5) // 5s grace

        val token = Jwts.builder()
            .claim("sid", sessionId.toString())
            .claim("nonce", nonce)
            .issuedAt(Date.from(now))
            .expiration(Date.from(expiresAt))
            .signWith(hmacKey)
            .compact()

        val qrId = generateUniqueQrId()
        activeQrCodes[normalizeQrId(qrId)] = ActiveQrCodeEntry(
            sessionId = sessionId,
            token = token,
            expiresAt = expiresAt
        )

        rotationState.currentToken = token
        rotationState.currentQrId = qrId
        rotationState.tokenGeneratedAt = now.toEpochMilli()
        rotationState.tokenExpiresAt = expiresAt.epochSecond
        return QrTokenInfo(
            token = token,
            qrId = qrId,
            rotationSeconds = rotationState.rotationSeconds,
            expiresAt = expiresAt.epochSecond,
            sequenceNumber = rotationState.sequenceNumber
        )
    }

    /**
     * Generate an HMAC-signed QR token for a specific session and cache it.
     */
    fun generateToken(sessionId: UUID): String =
        generateQrToken(sessionId)?.token ?: ""

    /**
     * Return current cached token + QR ID if still within rotation interval, or generate a fresh pair.
     */
    fun getCurrentQrInfo(sessionId: UUID): QrTokenInfo? {
        val state = activeRotations[sessionId] ?: return null
        val now = System.currentTimeMillis()
        if (state.currentToken.isNotEmpty() &&
            state.currentQrId.isNotEmpty() &&
            (now - state.tokenGeneratedAt < state.rotationSeconds * 1000L)
        ) {
            return QrTokenInfo(
                token = state.currentToken,
                qrId = state.currentQrId,
                rotationSeconds = state.rotationSeconds,
                expiresAt = state.tokenExpiresAt,
                sequenceNumber = state.sequenceNumber
            )
        }
        return generateQrToken(sessionId)
    }

    /**
     * Return current cached token if still within rotation interval, or generate a fresh one.
     */
    fun getCurrentToken(sessionId: UUID): String =
        getCurrentQrInfo(sessionId)?.token ?: ""

    /**
     * Resolves either a full scanned JWT QR token OR a manually entered rotating QR ID (e.g. "8F4K-29XM")
     * to its (sessionId, signedJwtToken) pair so manual entry uses the exact same verification pipeline.
     */
    fun resolveQrToken(rawInput: String): Pair<UUID, String>? {
        val trimmed = rawInput.trim()
        if (trimmed.isEmpty()) return null

        // Full signed JWT QR token path
        val parts = trimmed.split(".")
        if (parts.size == 3) {
            return try {
                val payload = String(Base64.getUrlDecoder().decode(parts[1]))
                val claims = com.fasterxml.jackson.databind.ObjectMapper().readTree(payload)
                val sid = UUID.fromString(claims.get("sid")?.asText())
                sid to trimmed
            } catch (_: Exception) {
                null
            }
        }

        // Short rotating QR ID path
        val normalized = normalizeQrId(trimmed)
        if (normalized.isEmpty()) return null
        val entry = activeQrCodes[normalized] ?: return null
        if (!Instant.now().isBefore(entry.expiresAt)) {
            activeQrCodes.remove(normalized)
            return null
        }
        if (!activeRotations.containsKey(entry.sessionId)) {
            activeQrCodes.remove(normalized)
            return null
        }
        return entry.sessionId to entry.token
    }

    /**
     * Validate a scanned QR token. Returns the session ID if valid, null otherwise.
     * Checks: signature integrity, expiry, replay.
     */
    fun validateToken(token: String, studentId: UUID): UUID? {
        return try {
            val claims = Jwts.parser()
                .verifyWith(hmacKey)
                .build()
                .parseSignedClaims(token)
                .payload

            val sessionId = UUID.fromString(claims.get("sid", String::class.java))
            val nonce = claims.get("nonce", String::class.java)

            // Check if session is active
            if (!activeRotations.containsKey(sessionId)) {
                log.debug("QR token rejected: session {} not active", sessionId)
                return null
            }

            // Replay protection: nonce + studentId pair must be unique
            val replayKey = "${nonce}:${studentId}"
            val tokenSet = consumedTokens[sessionId] ?: return null
            if (!tokenSet.add(replayKey)) {
                log.debug("QR token rejected: replay detected for {} in session {}", studentId, sessionId)
                return null
            }

            sessionId
        } catch (ex: Exception) {
            log.debug("QR token validation failed: {}", ex.message)
            null
        }
    }

    /**
     * Scheduled task: rotates QR tokens for all active sessions and broadcasts via WebSocket.
     * Runs every second, but only generates new tokens when each session's rotation interval has elapsed.
     */
    @Scheduled(fixedRate = 1000)
    fun rotateTokens() {
        val now = System.currentTimeMillis()
        pruneExpiredQrCodes(Instant.ofEpochMilli(now))
        activeRotations.forEach { (sessionId, state) ->
            val intervalMs = state.rotationSeconds * 1000L
            // Generate a new token when rotation interval has elapsed or sequenceNumber is 0
            if (state.tokenGeneratedAt == 0L || (now - state.tokenGeneratedAt >= intervalMs)) {
                state.sequenceNumber++
                val info = generateQrToken(sessionId)

                if (info != null) {
                    val payload = mapOf(
                        "token" to info.token,
                        "qrId" to info.qrId,
                        "rotationSeconds" to info.rotationSeconds,
                        "expiresAt" to info.expiresAt,
                        "sequenceNumber" to info.sequenceNumber
                    )

                    messagingTemplate.convertAndSend("/topic/session/$sessionId/qr", payload)
                }
            }
        }
    }

    /**
     * On startup, re-activate rotations for any sessions that are still ACTIVE.
     */
    @jakarta.annotation.PostConstruct
    fun restoreActiveRotations() {
        sessionRepository.findByStatus(SessionStatus.ACTIVE).forEach { session ->
            startRotation(session)
            log.info("Restored QR rotation for active session {}", session.id)
        }
    }
}
