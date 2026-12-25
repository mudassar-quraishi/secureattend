package com.secureattend.notification

import com.fasterxml.jackson.databind.ObjectMapper
import com.secureattend.common.entity.User
import com.secureattend.common.entity.UserRole
import com.secureattend.common.entity.UserStatus
import com.secureattend.config.EmailProperties
import com.secureattend.config.SecureAttendProperties
import com.sun.net.httpserver.HttpServer
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import java.net.InetSocketAddress
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference

class EmailServiceTest {

    private val objectMapper = ObjectMapper()

    @Test
    fun `sends themed student approval email to resend endpoint and escapes html`() {
        val capturedAuth = AtomicReference<String>()
        val capturedPath = AtomicReference<String>()
        val capturedBody = AtomicReference<String>()
        val server = HttpServer.create(InetSocketAddress(0), 0)
        server.createContext("/emails") { exchange ->
            capturedAuth.set(exchange.requestHeaders.getFirst("Authorization"))
            capturedPath.set(exchange.requestURI.path)
            capturedBody.set(exchange.requestBody.bufferedReader().readText())
            val resp = """{"id":"email_test_123"}""".toByteArray()
            exchange.responseHeaders.add("Content-Type", "application/json")
            exchange.sendResponseHeaders(200, resp.size.toLong())
            exchange.responseBody.use { it.write(resp) }
        }
        server.start()

        try {
            val port = server.address.port
            val service = EmailService(
                SecureAttendProperties(
                    email = EmailProperties(
                        enabled = true,
                        resendApiKey = "re_test_key",
                        from = "KIET SecureAttend <noreply@secureattend.mudassar.cv>",
                        portalUrl = "https://secureattend.mudassar.cv",
                        apiBaseUrl = "http://127.0.0.1:$port",
                        timeoutSeconds = 5
                    )
                )
            )
            val student = User(
                email = "student.test@kiet.edu",
                username = "studenttest",
                passwordHash = "hash",
                fullName = "Rijul <Script> Jain",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE,
                branch = "MCA",
                year = 2,
                semester = 3,
                section = "C",
                rollNo = "25161179"
            )

            val sent = service.sendAccountApprovedEmailBlocking(student)
            assertTrue(sent)
            assertEquals("Bearer re_test_key", capturedAuth.get())
            assertEquals("/emails", capturedPath.get())

            val json = objectMapper.readTree(capturedBody.get())
            assertEquals("KIET SecureAttend <noreply@secureattend.mudassar.cv>", json["from"].asText())
            assertEquals("student.test@kiet.edu", json["to"][0].asText())
            assertEquals("Your KIET SecureAttend Student Account Is Approved", json["subject"].asText())

            val html = json["html"].asText()
            // Brand theme colors
            assertTrue(html.contains("#1B4568"))
            assertTrue(html.contains("#F36621"))
            assertTrue(html.contains("#F6F8FC"))
            assertTrue(html.contains("#10B981"))
            // HTML escaping prevents XSS
            assertFalse(html.contains("<Script>"))
            assertTrue(html.contains("&lt;Script&gt;"))
            // Student metadata & onboarding steps + CTA
            assertTrue(html.contains("25161179"))
            assertTrue(html.contains("Year 2"))
            assertTrue(html.contains("Semester 3"))
            assertTrue(html.contains("Sec C"))
            assertTrue(html.contains("enroll your face profile"))
            assertTrue(html.contains("https://secureattend.mudassar.cv/login"))
            assertTrue(html.contains("https://secureattend.mudassar.cv/icons/Icon-192.png"))

            val text = json["text"].asText()
            assertTrue(text.contains("Student account (student.test@kiet.edu) has been approved"))
            assertTrue(text.contains("https://secureattend.mudassar.cv/login"))
        } finally {
            server.stop(0)
        }
    }

    @Test
    fun `renders faculty-specific details and next steps`() {
        val service = EmailService(SecureAttendProperties())
        val faculty = User(
            email = "prof.test@kiet.edu",
            username = "proftest",
            passwordHash = "hash",
            fullName = "Prof. Test",
            role = UserRole.FACULTY,
            status = UserStatus.ACTIVE,
            branch = "CSE",
            employeeId = "EMP-420"
        )

        val html = service.buildAccountApprovedHtml(faculty)
        assertTrue(html.contains("Faculty account"))
        assertTrue(html.contains("Department"))
        assertTrue(html.contains("Employee ID"))
        assertTrue(html.contains("EMP-420"))
        assertTrue(html.contains("Start live QR"))
        assertFalse(html.contains("University Roll No"))
    }

    @Test
    fun `sends themed password reset email with encoded token link and expiry`() {
        val capturedBody = AtomicReference<String>()
        val server = HttpServer.create(InetSocketAddress(0), 0)
        server.createContext("/emails") { exchange ->
            capturedBody.set(exchange.requestBody.bufferedReader().readText())
            val resp = """{"id":"email_reset_456"}""".toByteArray()
            exchange.responseHeaders.add("Content-Type", "application/json")
            exchange.sendResponseHeaders(200, resp.size.toLong())
            exchange.responseBody.use { it.write(resp) }
        }
        server.start()

        try {
            val port = server.address.port
            val service = EmailService(
                SecureAttendProperties(
                    email = EmailProperties(
                        enabled = true,
                        resendApiKey = "re_test_key",
                        from = "KIET SecureAttend <noreply@secureattend.mudassar.cv>",
                        portalUrl = "https://secureattend.mudassar.cv",
                        apiBaseUrl = "http://127.0.0.1:$port",
                        timeoutSeconds = 5,
                        resetTokenExpiryMinutes = 30
                    )
                )
            )
            val user = User(
                email = "reset.user@kiet.edu",
                passwordHash = "hash",
                fullName = "Aarav <Test> Verma",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE
            )

            assertTrue(service.sendPasswordResetEmailBlocking(user, "tok_abc+123"))

            val json = objectMapper.readTree(capturedBody.get())
            assertEquals("Reset Your KIET SecureAttend Password", json["subject"].asText())
            val html = json["html"].asText()
            assertTrue(html.contains("#1B4568"))
            assertTrue(html.contains("#F36621"))
            assertTrue(html.contains("30 minutes"))
            assertTrue(html.contains("https://secureattend.mudassar.cv/reset-password?token=tok_abc%2B123"))
            assertFalse(html.contains("<Test>"))
            assertTrue(html.contains("&lt;Test&gt;"))

            val text = json["text"].asText()
            assertTrue(text.contains("https://secureattend.mudassar.cv/reset-password?token=tok_abc%2B123"))
            assertTrue(text.contains("30 minutes"))
        } finally {
            server.stop(0)
        }
    }

    @Test
    fun `sends themed account invite email for imported users with 24h setup link`() {
        val capturedBody = AtomicReference<String>()
        val server = HttpServer.create(InetSocketAddress(0), 0)
        server.createContext("/emails") { exchange ->
            capturedBody.set(exchange.requestBody.bufferedReader().readText())
            val resp = """{"id":"email_invite_789"}""".toByteArray()
            exchange.responseHeaders.add("Content-Type", "application/json")
            exchange.sendResponseHeaders(200, resp.size.toLong())
            exchange.responseBody.use { it.write(resp) }
        }
        server.start()

        try {
            val port = server.address.port
            val service = EmailService(
                SecureAttendProperties(
                    email = EmailProperties(
                        enabled = true,
                        resendApiKey = "re_test_key",
                        from = "KIET SecureAttend <noreply@secureattend.mudassar.cv>",
                        portalUrl = "https://secureattend.mudassar.cv",
                        apiBaseUrl = "http://127.0.0.1:$port",
                        timeoutSeconds = 5,
                        inviteTokenExpiryHours = 24
                    )
                )
            )
            val faculty = User(
                email = "meera.singh@kiet.edu",
                username = "dr_meera",
                passwordHash = "hash",
                fullName = "Dr. Meera <Singh>",
                role = UserRole.FACULTY,
                status = UserStatus.ACTIVE,
                branch = "CSE",
                employeeId = "EMP-2001"
            )

            assertTrue(service.sendAccountInviteEmailBlocking(faculty, "inv_tok/123"))

            val json = objectMapper.readTree(capturedBody.get())
            assertEquals("Welcome to KIET SecureAttend — Set Your Faculty Password", json["subject"].asText())
            val html = json["html"].asText()
            assertTrue(html.contains("#1B4568"))
            assertTrue(html.contains("#F36621"))
            assertTrue(html.contains("24 hours"))
            assertTrue(html.contains("EMP-2001"))
            assertTrue(html.contains("https://secureattend.mudassar.cv/reset-password?token=inv_tok%2F123"))
            assertFalse(html.contains("<Singh>"))
            assertTrue(html.contains("&lt;Singh&gt;"))

            val text = json["text"].asText()
            assertTrue(text.contains("https://secureattend.mudassar.cv/reset-password?token=inv_tok%2F123"))
            assertTrue(text.contains("24 hours"))
        } finally {
            server.stop(0)
        }
    }

    @Test
    fun `skips sending when disabled or api key missing and handles provider failure gracefully`() {
        val calls = AtomicInteger(0)
        val server = HttpServer.create(InetSocketAddress(0), 0)
        server.createContext("/emails") { exchange ->
            calls.incrementAndGet()
            val resp = """{"message":"boom"}""".toByteArray()
            exchange.sendResponseHeaders(500, resp.size.toLong())
            exchange.responseBody.use { it.write(resp) }
        }
        server.start()

        try {
            val port = server.address.port
            val user = User(
                email = "u@kiet.edu",
                passwordHash = "hash",
                fullName = "Test User",
                role = UserRole.STUDENT,
                status = UserStatus.ACTIVE
            )

            val missingKey = EmailService(
                SecureAttendProperties(
                    email = EmailProperties(
                        enabled = true,
                        resendApiKey = "",
                        apiBaseUrl = "http://127.0.0.1:$port"
                    )
                )
            )
            assertFalse(missingKey.sendAccountApprovedEmailBlocking(user))
            assertEquals(0, calls.get())

            val disabled = EmailService(
                SecureAttendProperties(
                    email = EmailProperties(
                        enabled = false,
                        resendApiKey = "re_test_key",
                        apiBaseUrl = "http://127.0.0.1:$port"
                    )
                )
            )
            assertFalse(disabled.sendAccountApprovedEmailBlocking(user))
            assertEquals(0, calls.get())

            val failing = EmailService(
                SecureAttendProperties(
                    email = EmailProperties(
                        enabled = true,
                        resendApiKey = "re_test_key",
                        apiBaseUrl = "http://127.0.0.1:$port",
                        timeoutSeconds = 5
                    )
                )
            )
            assertFalse(failing.sendAccountApprovedEmailBlocking(user))
            assertEquals(1, calls.get())
        } finally {
            server.stop(0)
        }
    }
}
