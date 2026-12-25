package com.secureattend.session

import com.secureattend.common.entity.Course
import com.secureattend.common.entity.Session
import com.secureattend.common.entity.SessionStatus
import com.secureattend.common.repository.SessionRepository
import com.secureattend.config.QrProperties
import com.secureattend.config.SecureAttendProperties
import io.mockk.every
import io.mockk.mockk
import org.junit.jupiter.api.Assertions.*
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.springframework.messaging.simp.SimpMessagingTemplate
import java.util.UUID

class QrTokenServiceTest {

    private val props = SecureAttendProperties(
        qr = QrProperties(
            hmacSecret = "test-qr-hmac-secret-change-in-prod-min-32-chars!!",
            defaultRotationSeconds = 15
        )
    )
    private val messagingTemplate = mockk<SimpMessagingTemplate>(relaxed = true)
    private val sessionRepository = mockk<SessionRepository>(relaxed = true)
    private lateinit var qrTokenService: QrTokenService

    private val sessionId = UUID.randomUUID()
    private val facultyId = UUID.randomUUID()
    private val courseId = UUID.randomUUID()
    private val student1Id = UUID.randomUUID()
    private val student2Id = UUID.randomUUID()

    private lateinit var activeSession: Session

    @BeforeEach
    fun setUp() {
        qrTokenService = QrTokenService(props, messagingTemplate, sessionRepository)

        activeSession = Session(
            id = sessionId,
            courseId = courseId,
            facultyId = facultyId,
            geofenceLat = 28.5355,
            geofenceLon = 77.3910,
            geofenceRadiusMeters = 50,
            qrRotationSeconds = 15,
            status = SessionStatus.ACTIVE
        )
        qrTokenService.startRotation(activeSession)
    }

    @Test
    fun `generateToken and validateToken succeed for fresh token`() {
        val token = qrTokenService.generateToken(sessionId)
        assertNotNull(token)
        assertTrue(token.isNotEmpty())

        val validatedSessionId = qrTokenService.validateToken(token, student1Id)
        assertEquals(sessionId, validatedSessionId)
    }

    @Test
    fun `replay protection blocks second scan by same student on same token`() {
        val token = qrTokenService.generateToken(sessionId)

        // First scan succeeds
        val firstResult = qrTokenService.validateToken(token, student1Id)
        assertEquals(sessionId, firstResult)

        // Replay scan by same student with same token is rejected
        val secondResult = qrTokenService.validateToken(token, student1Id)
        assertNull(secondResult, "Replay scan by same student should be rejected")
    }

    @Test
    fun `different students can scan the same token nonce once each`() {
        val token = qrTokenService.generateToken(sessionId)

        val student1Result = qrTokenService.validateToken(token, student1Id)
        assertEquals(sessionId, student1Result)

        val student2Result = qrTokenService.validateToken(token, student2Id)
        assertEquals(sessionId, student2Result)
    }

    @Test
    fun `validateToken returns null when session rotation has stopped`() {
        val token = qrTokenService.generateToken(sessionId)
        qrTokenService.stopRotation(sessionId)

        val result = qrTokenService.validateToken(token, student1Id)
        assertNull(result, "Token should be invalid once session rotation is stopped")
    }

    @Test
    fun `validateToken returns null for tampered token`() {
        val token = qrTokenService.generateToken(sessionId)
        val tamperedToken = token.dropLast(4) + "abcd"

        val result = qrTokenService.validateToken(tamperedToken, student1Id)
        assertNull(result, "Tampered token signature should fail validation")
    }

    @Test
    fun `getCurrentToken caches token within rotation interval`() {
        val token1 = qrTokenService.getCurrentToken(sessionId)
        val token2 = qrTokenService.getCurrentToken(sessionId)

        assertEquals(token1, token2, "Token should be cached during rotation interval")
    }

    @Test
    fun `generateQrToken and getCurrentQrInfo produce cached XXXX-XXXX QR ID using unambiguous alphabet`() {
        val info1 = qrTokenService.getCurrentQrInfo(sessionId)
        assertNotNull(info1)
        assertTrue(Regex("^[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}$").matches(info1!!.qrId))
        assertTrue(info1.token.isNotEmpty())

        val info2 = qrTokenService.getCurrentQrInfo(sessionId)
        assertEquals(info1.token, info2?.token)
        assertEquals(info1.qrId, info2?.qrId)
    }

    @Test
    fun `resolveQrToken resolves exact, lowercase, hyphen-less QR IDs and full JWTs`() {
        val info = qrTokenService.generateQrToken(sessionId)!!

        val exactResolved = qrTokenService.resolveQrToken(info.qrId)
        assertEquals(sessionId to info.token, exactResolved)

        val lowerNoHyphen = info.qrId.lowercase().replace("-", "")
        val normalizedResolved = qrTokenService.resolveQrToken("  $lowerNoHyphen  ")
        assertEquals(sessionId to info.token, normalizedResolved)

        val jwtResolved = qrTokenService.resolveQrToken(info.token)
        assertEquals(sessionId to info.token, jwtResolved)

        assertNull(qrTokenService.resolveQrToken("ZZZZ-9999"))
        assertNull(qrTokenService.resolveQrToken("   "))
    }

    @Test
    fun `resolveQrToken returns null once session rotation has stopped`() {
        val info = qrTokenService.generateQrToken(sessionId)!!
        qrTokenService.stopRotation(sessionId)

        assertNull(qrTokenService.resolveQrToken(info.qrId))
    }

    @Test
    fun `replay protection blocks manual QR ID after JWT scan and vice versa`() {
        val info = qrTokenService.generateQrToken(sessionId)!!

        // Student scans QR image (JWT) first
        val firstScan = qrTokenService.validateToken(info.token, student1Id)
        assertEquals(sessionId, firstScan)

        // Student then tries to submit the paired QR ID -> resolves to the same JWT & nonce -> blocked
        val resolvedFromQrId = qrTokenService.resolveQrToken(info.qrId)
        assertNotNull(resolvedFromQrId)
        val secondAttempt = qrTokenService.validateToken(resolvedFromQrId!!.second, student1Id)
        assertNull(secondAttempt, "Submitting paired QR ID after scanning JWT must be blocked as replay")

        // Another student uses manual QR ID first, then tries scanning the JWT -> blocked
        val student2Manual = qrTokenService.resolveQrToken(info.qrId.lowercase().replace("-", ""))!!
        assertEquals(sessionId, qrTokenService.validateToken(student2Manual.second, student2Id))
        assertNull(
            qrTokenService.validateToken(info.token, student2Id),
            "Scanning JWT after submitting paired QR ID must be blocked as replay"
        )
    }

    @Test
    fun `updateRotationInterval updates active rotation in place without clearing consumed tokens`() {
        val info = qrTokenService.generateQrToken(sessionId)!!
        assertEquals(sessionId, qrTokenService.validateToken(info.token, student1Id))

        qrTokenService.updateRotationInterval(sessionId, 30)

        // Cached info immediately reports the updated rotation interval
        val current = qrTokenService.getCurrentQrInfo(sessionId)!!
        assertEquals(30, current.rotationSeconds)
        assertEquals(info.token, current.token)
        assertEquals(info.qrId, current.qrId)

        // Replay protection for already-marked student remains intact
        assertNull(
            qrTokenService.validateToken(info.token, student1Id),
            "Updating rotation interval must not clear consumedTokens for already-marked students"
        )
        // Unscanned student can still validate the active token
        assertEquals(sessionId, qrTokenService.validateToken(info.token, student2Id))
    }
}
