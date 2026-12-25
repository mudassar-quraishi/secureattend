package com.secureattend.notification

import com.secureattend.common.entity.User
import com.secureattend.common.entity.UserRole
import com.secureattend.config.SecureAttendProperties
import org.slf4j.LoggerFactory
import org.springframework.http.MediaType
import org.springframework.stereotype.Service
import org.springframework.web.reactive.function.client.WebClient
import org.springframework.web.util.HtmlUtils
import java.net.URLEncoder
import java.nio.charset.StandardCharsets
import java.time.Duration
import java.time.Year

/**
 * Transactional email delivery backed by Resend's REST API.
 * Gracefully no-ops when disabled or when RESEND_API_KEY is not configured.
 */
@Service
class EmailService(
    private val props: SecureAttendProperties
) {
    private val log = LoggerFactory.getLogger(javaClass)

    private val resendClient: WebClient by lazy {
        WebClient.builder()
            .baseUrl(props.email.apiBaseUrl.trimEnd('/'))
            .build()
    }

    /**
     * Dispatches a KIET SecureAttend-themed approval email asynchronously so admin
     * approval responses remain fast and resilient to external mail outages.
     */
    fun sendAccountApprovedEmail(user: User) {
        if (!props.email.enabled) {
            log.debug("Email disabled; skipping approval email for {}", user.email)
            return
        }
        val apiKey = props.email.resendApiKey.trim()
        if (apiKey.isEmpty()) {
            log.debug("RESEND_API_KEY not configured; skipping approval email for {}", user.email)
            return
        }

        val payload = buildAccountApprovedPayload(user)
        dispatchEmailAsync(user.email, "approval", payload)
    }

    /**
     * Dispatches a KIET SecureAttend-themed password reset email asynchronously.
     */
    fun sendPasswordResetEmail(user: User, rawToken: String) {
        if (!props.email.enabled) {
            log.debug("Email disabled; skipping password reset email for {}", user.email)
            return
        }
        if (props.email.resendApiKey.trim().isEmpty()) {
            log.debug("RESEND_API_KEY not configured; skipping password reset email for {}", user.email)
            return
        }

        val payload = buildPasswordResetPayload(user, rawToken)
        dispatchEmailAsync(user.email, "password reset", payload)
    }

    /**
     * Dispatches a KIET SecureAttend-themed account invite email asynchronously so newly
     * imported students/faculty can set their own password.
     */
    fun sendAccountInviteEmail(user: User, rawToken: String): Boolean {
        if (!props.email.enabled) {
            log.debug("Email disabled; skipping invite email for {}", user.email)
            return false
        }
        if (props.email.resendApiKey.trim().isEmpty()) {
            log.debug("RESEND_API_KEY not configured; skipping invite email for {}", user.email)
            return false
        }

        dispatchEmailAsync(user.email, "account invite", buildAccountInvitePayload(user, rawToken))
        return true
    }

    /**
     * Synchronous variant used internally and in tests to verify exact delivery status.
     */
    internal fun sendAccountApprovedEmailBlocking(user: User): Boolean =
        dispatchEmailBlocking(user.email, "approval", buildAccountApprovedPayload(user))

    internal fun sendPasswordResetEmailBlocking(user: User, rawToken: String): Boolean =
        dispatchEmailBlocking(user.email, "password reset", buildPasswordResetPayload(user, rawToken))

    internal fun sendAccountInviteEmailBlocking(user: User, rawToken: String): Boolean =
        dispatchEmailBlocking(user.email, "account invite", buildAccountInvitePayload(user, rawToken))

    private fun dispatchEmailAsync(recipient: String, kind: String, payload: Map<String, Any>) {
        val apiKey = props.email.resendApiKey.trim()
        resendClient.post()
            .uri("/emails")
            .header("Authorization", "Bearer $apiKey")
            .contentType(MediaType.APPLICATION_JSON)
            .bodyValue(payload)
            .retrieve()
            .bodyToMono(String::class.java)
            .timeout(Duration.ofSeconds(props.email.timeoutSeconds))
            .subscribe(
                { body -> log.info("Sent {} email to {} (response: {})", kind, recipient, body) },
                { err -> log.warn("Failed to send {} email to {}: {}", kind, recipient, err.message) }
            )
    }

    private fun dispatchEmailBlocking(recipient: String, kind: String, payload: Map<String, Any>): Boolean {
        if (!props.email.enabled || props.email.resendApiKey.isBlank()) {
            return false
        }
        return try {
            val response = resendClient.post()
                .uri("/emails")
                .header("Authorization", "Bearer ${props.email.resendApiKey.trim()}")
                .contentType(MediaType.APPLICATION_JSON)
                .bodyValue(payload)
                .retrieve()
                .bodyToMono(String::class.java)
                .timeout(Duration.ofSeconds(props.email.timeoutSeconds))
                .block()
            log.info("Sent {} email to {} (response: {})", kind, recipient, response)
            true
        } catch (ex: Exception) {
            log.warn("Failed to send {} email to {}: {}", kind, recipient, ex.message)
            false
        }
    }

    internal fun buildAccountApprovedPayload(user: User): Map<String, Any> {
        val roleLabel = when (user.role) {
            UserRole.STUDENT -> "Student"
            UserRole.FACULTY -> "Faculty"
            UserRole.ADMIN -> "Administrator"
        }
        return mapOf(
            "from" to props.email.from.trim(),
            "to" to listOf(user.email),
            "subject" to "Your KIET SecureAttend $roleLabel Account Is Approved",
            "html" to buildAccountApprovedHtml(user),
            "text" to buildAccountApprovedText(user)
        )
    }

    internal fun buildPasswordResetPayload(user: User, rawToken: String): Map<String, Any> {
        return mapOf(
            "from" to props.email.from.trim(),
            "to" to listOf(user.email),
            "subject" to "Reset Your KIET SecureAttend Password",
            "html" to buildPasswordResetHtml(user, rawToken),
            "text" to buildPasswordResetText(user, rawToken)
        )
    }

    internal fun buildPasswordResetHtml(user: User, rawToken: String): String {
        val portalBase = props.email.portalUrl.trim().trimEnd('/')
        val encodedToken = URLEncoder.encode(rawToken, StandardCharsets.UTF_8)
        val resetUrl = "$portalBase/reset-password?token=$encodedToken"
        val expiryMinutes = props.email.resetTokenExpiryMinutes

        val safeName = esc(user.fullName)
        val safeEmail = esc(user.email)
        val safeResetUrl = esc(resetUrl)

        val bodyHtml = """
              <!-- Status Pill -->
              <div style="margin-bottom:16px;">
                <span style="display:inline-block;padding:5px 12px;border-radius:999px;background-color:#FFF3ED;border:1px solid #FDBA74;color:#D65214;font-size:11px;font-weight:700;letter-spacing:0.6px;text-transform:uppercase;">
                  &#128274;&nbsp;Password Reset Request
                </span>
              </div>

              <h1 style="margin:0 0 10px 0;font-size:22px;line-height:1.3;font-weight:800;color:#0F172A;">
                Reset your password, $safeName
              </h1>
              <p style="margin:0 0 22px 0;font-size:14.5px;line-height:1.6;color:#475569;">
                We received a request to reset the password for your <strong>KIET SecureAttend</strong> account (<span style="color:#0F172A;font-weight:600;">$safeEmail</span>). Click the button below to choose a new password.
              </p>

              <!-- Security & Expiry Notice -->
              <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="background-color:#F8FAFD;border:1px solid #E6ECF5;border-left:4px solid #F36621;border-radius:10px;padding:14px 16px;margin-bottom:26px;">
                <tr>
                  <td style="padding-bottom:6px;font-size:11px;font-weight:700;color:#1B4568;letter-spacing:0.8px;text-transform:uppercase;">
                    Security Details
                  </td>
                </tr>
                <tr>
                  <td style="font-size:13px;line-height:1.6;color:#0F172A;">
                    &bull;&nbsp;This link expires in <strong>$expiryMinutes minutes</strong> and can only be used <strong>once</strong>.<br />
                    &bull;&nbsp;Your new password must be at least <strong>8 characters</strong> long.<br />
                    &bull;&nbsp;If you did not request this reset, you can safely ignore this email &mdash; your password will remain unchanged.
                  </td>
                </tr>
              </table>

              <!-- CTA Button -->
              <table role="presentation" cellspacing="0" cellpadding="0" border="0" style="margin:0 auto 20px auto;">
                <tr>
                  <td align="center" style="border-radius:10px;background-color:#F36621;">
                    <a href="$safeResetUrl" target="_blank" rel="noopener noreferrer"
                       style="display:inline-block;padding:13px 28px;font-size:14px;font-weight:700;color:#FFFFFF;text-decoration:none;border-radius:10px;">
                      Reset Password &rarr;
                    </a>
                  </td>
                </tr>
              </table>

              <p style="margin:0;font-size:12px;line-height:1.5;color:#64748B;text-align:center;">
                Button not working? Copy and open this link in your browser:<br />
                <a href="$safeResetUrl" style="color:#1B4568;text-decoration:underline;word-break:break-all;">$safeResetUrl</a>
              </p>
        """.trimIndent()

        return wrapEmailLayout(
            title = "Reset Your Password — KIET SecureAttend",
            footerNote = "This is an automated security email for your account. Never share your password reset link with anyone.",
            bodyHtml = bodyHtml
        )
    }

    internal fun buildPasswordResetText(user: User, rawToken: String): String {
        val portalBase = props.email.portalUrl.trim().trimEnd('/')
        val encodedToken = URLEncoder.encode(rawToken, StandardCharsets.UTF_8)
        val resetUrl = "$portalBase/reset-password?token=$encodedToken"
        val expiryMinutes = props.email.resetTokenExpiryMinutes
        return """
            KIET SecureAttend — Password Reset Request

            Hello ${user.fullName},

            We received a request to reset the password for your KIET SecureAttend account (${user.email}).

            Reset your password using this link (valid for $expiryMinutes minutes, single-use):
            $resetUrl

            If you did not request this reset, you can safely ignore this email — your password will remain unchanged.

            — KIET SecureAttend Institutional Attendance Portal
        """.trimIndent()
    }

    internal fun buildAccountInvitePayload(user: User, rawToken: String): Map<String, Any> {
        val roleLabel = when (user.role) {
            UserRole.STUDENT -> "Student"
            UserRole.FACULTY -> "Faculty"
            UserRole.ADMIN -> "Administrator"
        }
        return mapOf(
            "from" to props.email.from.trim(),
            "to" to listOf(user.email),
            "subject" to "Welcome to KIET SecureAttend — Set Your $roleLabel Password",
            "html" to buildAccountInviteHtml(user, rawToken),
            "text" to buildAccountInviteText(user, rawToken)
        )
    }

    internal fun buildAccountInviteHtml(user: User, rawToken: String): String {
        val roleLabel = when (user.role) {
            UserRole.STUDENT -> "Student"
            UserRole.FACULTY -> "Faculty"
            UserRole.ADMIN -> "Administrator"
        }
        val portalBase = props.email.portalUrl.trim().trimEnd('/')
        val encodedToken = URLEncoder.encode(rawToken, StandardCharsets.UTF_8)
        val setPasswordUrl = "$portalBase/reset-password?token=$encodedToken"
        val expiryHours = props.email.inviteTokenExpiryHours

        val safeName = esc(user.fullName)
        val safeEmail = esc(user.email)
        val safeRole = esc(roleLabel)
        val safeUrl = esc(setPasswordUrl)

        val detailRows = buildAccountSummaryRows(user, safeName, safeEmail, safeRole)
        val rowsHtml = renderSummaryRowsHtml(detailRows)

        val nextStepHint = if (user.role == UserRole.FACULTY) {
            "After setting your password, sign in to manage your courses, start live attendance sessions, and monitor student attendance."
        } else {
            "After setting your password, sign in to enroll your face profile, bind your device under <strong>Setup</strong>, and mark attendance during live lectures."
        }

        val bodyHtml = """
              <!-- Status Pill -->
              <div style="margin-bottom:16px;">
                <span style="display:inline-block;padding:5px 12px;border-radius:999px;background-color:#EEF4FA;border:1px solid #BFDBFE;color:#1B4568;font-size:11px;font-weight:700;letter-spacing:0.6px;text-transform:uppercase;">
                  &#9679;&nbsp;Account Created
                </span>
              </div>

              <h1 style="margin:0 0 10px 0;font-size:22px;line-height:1.3;font-weight:800;color:#0F172A;">
                Welcome to KIET SecureAttend, $safeName!
              </h1>
              <p style="margin:0 0 22px 0;font-size:14.5px;line-height:1.6;color:#475569;">
                Your administrator has created a <strong>$safeRole account</strong> for you on the <strong>KIET SecureAttend</strong> portal. Set your personal password using the button below to activate your login.
              </p>

              <!-- Account Details Summary -->
              <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="background-color:#F8FAFD;border:1px solid #E6ECF5;border-radius:12px;padding:14px 18px;margin-bottom:22px;">
                <tr>
                  <td colspan="2" style="padding-bottom:8px;font-size:10.5px;font-weight:700;color:#1B4568;letter-spacing:0.9px;text-transform:uppercase;">
                    Your Account Details
                  </td>
                </tr>
                $rowsHtml
                <tr>
                  <td style="padding:10px 0 2px 0;font-size:13px;color:#64748B;">Status</td>
                  <td style="padding:10px 0 2px 0;font-size:13px;color:#10B981;font-weight:700;text-align:right;">&#10003;&nbsp;Ready for setup</td>
                </tr>
              </table>

              <!-- Next Steps Box -->
              <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="background-color:#FFF3ED;border-left:4px solid #F36621;border-radius:10px;padding:14px 16px;margin-bottom:26px;">
                <tr>
                  <td style="padding-bottom:6px;font-size:11px;font-weight:700;color:#D65214;letter-spacing:0.8px;text-transform:uppercase;">
                    Getting Started
                  </td>
                </tr>
                <tr>
                  <td style="font-size:13px;line-height:1.6;color:#0F172A;">
                    &bull;&nbsp;Click <strong>Set Your Password</strong> below (link expires in <strong>$expiryHours hours</strong>, single-use).<br />
                    &bull;&nbsp;Choose a strong password with at least <strong>8 characters</strong>.<br />
                    &bull;&nbsp;$nextStepHint
                  </td>
                </tr>
              </table>

              <!-- CTA Button -->
              <table role="presentation" cellspacing="0" cellpadding="0" border="0" style="margin:0 auto 20px auto;">
                <tr>
                  <td align="center" style="border-radius:10px;background-color:#F36621;">
                    <a href="$safeUrl" target="_blank" rel="noopener noreferrer"
                       style="display:inline-block;padding:13px 28px;font-size:14px;font-weight:700;color:#FFFFFF;text-decoration:none;border-radius:10px;">
                      Set Your Password &rarr;
                    </a>
                  </td>
                </tr>
              </table>

              <p style="margin:0;font-size:12px;line-height:1.5;color:#64748B;text-align:center;">
                Button not working? Copy and open this link in your browser:<br />
                <a href="$safeUrl" style="color:#1B4568;text-decoration:underline;word-break:break-all;">$safeUrl</a>
              </p>
        """.trimIndent()

        return wrapEmailLayout(
            title = "Welcome to KIET SecureAttend — Set Your Password",
            footerNote = "This link is private and single-use. If you need a new link after it expires, use Forgot Password on the login page.",
            bodyHtml = bodyHtml
        )
    }

    internal fun buildAccountInviteText(user: User, rawToken: String): String {
        val roleLabel = when (user.role) {
            UserRole.STUDENT -> "Student"
            UserRole.FACULTY -> "Faculty"
            UserRole.ADMIN -> "Administrator"
        }
        val portalBase = props.email.portalUrl.trim().trimEnd('/')
        val encodedToken = URLEncoder.encode(rawToken, StandardCharsets.UTF_8)
        val setPasswordUrl = "$portalBase/reset-password?token=$encodedToken"
        val expiryHours = props.email.inviteTokenExpiryHours
        return """
            Welcome to KIET SecureAttend!

            Hello ${user.fullName},

            Your administrator has created a $roleLabel account for you (${user.email}).

            Set your password using this link (valid for $expiryHours hours, single-use):
            $setPasswordUrl

            If the link expires, click "Forgot Password?" on the login page to request a new one.

            — KIET SecureAttend Institutional Attendance Portal
        """.trimIndent()
    }

    internal fun buildAccountApprovedHtml(user: User): String {
        val roleLabel = when (user.role) {
            UserRole.STUDENT -> "Student"
            UserRole.FACULTY -> "Faculty"
            UserRole.ADMIN -> "Administrator"
        }
        val portalBase = props.email.portalUrl.trim().trimEnd('/')
        val loginUrl = "$portalBase/login"

        val safeName = esc(user.fullName)
        val safeEmail = esc(user.email)
        val safeRole = esc(roleLabel)
        val safeLoginUrl = esc(loginUrl)

        val rowsHtml = renderSummaryRowsHtml(buildAccountSummaryRows(user, safeName, safeEmail, safeRole))

        val nextSteps = if (user.role == UserRole.FACULTY) {
            listOf(
                "Sign in to the portal using your approved email or username and password.",
                "View your assigned courses, enrolled students, and attendance matrices from the dashboard.",
                "Start live QR &amp; geofenced attendance sessions and review flagged check-ins anytime."
            )
        } else {
            listOf(
                "Sign in to the web portal or mobile app using your approved email or username and password.",
                "Open <strong>Setup</strong> to enroll your face profile and bind your device.",
                "Scan the live classroom QR code during lectures to record verified attendance."
            )
        }

        val stepsHtml = nextSteps.mapIndexed { idx, step ->
            """
            <tr>
              <td style="padding:5px 10px 5px 0;vertical-align:top;width:24px;">
                <span style="display:inline-block;width:20px;height:20px;line-height:20px;text-align:center;border-radius:999px;background-color:#F36621;color:#FFFFFF;font-size:11px;font-weight:700;">${idx + 1}</span>
              </td>
              <td style="padding:5px 0;font-size:13px;line-height:1.5;color:#0F172A;">$step</td>
            </tr>
            """.trimIndent()
        }.joinToString("\n")

        val bodyHtml = """
              <!-- Status Pill -->
              <div style="margin-bottom:16px;">
                <span style="display:inline-block;padding:5px 12px;border-radius:999px;background-color:#ECFDF5;border:1px solid #A7F3D0;color:#047857;font-size:11px;font-weight:700;letter-spacing:0.6px;text-transform:uppercase;">
                  &#9679;&nbsp;Account Approved
                </span>
              </div>

              <h1 style="margin:0 0 10px 0;font-size:22px;line-height:1.3;font-weight:800;color:#0F172A;">
                Welcome aboard, $safeName!
              </h1>
              <p style="margin:0 0 22px 0;font-size:14.5px;line-height:1.6;color:#475569;">
                Great news &mdash; your <strong>KIET SecureAttend $safeRole account</strong> has been reviewed and approved by the administrator. Your account is now <strong>active</strong> and ready to use.
              </p>

              <!-- Account Details Summary -->
              <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="background-color:#F8FAFD;border:1px solid #E6ECF5;border-radius:12px;padding:14px 18px;margin-bottom:22px;">
                <tr>
                  <td colspan="2" style="padding-bottom:8px;font-size:10.5px;font-weight:700;color:#1B4568;letter-spacing:0.9px;text-transform:uppercase;">
                    Account Summary
                  </td>
                </tr>
                $rowsHtml
                <tr>
                  <td style="padding:10px 0 2px 0;font-size:13px;color:#64748B;">Account Status</td>
                  <td style="padding:10px 0 2px 0;font-size:13px;color:#10B981;font-weight:700;text-align:right;">&#10003;&nbsp;Active</td>
                </tr>
              </table>

              <!-- Next Steps Box -->
              <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="background-color:#FFF3ED;border-left:4px solid #F36621;border-radius:10px;padding:14px 16px;margin-bottom:26px;">
                <tr>
                  <td style="padding-bottom:8px;font-size:11px;font-weight:700;color:#D65214;letter-spacing:0.8px;text-transform:uppercase;">
                    Getting Started
                  </td>
                </tr>
                <tr>
                  <td>
                    <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0">
                      $stepsHtml
                    </table>
                  </td>
                </tr>
              </table>

              <!-- CTA Button -->
              <table role="presentation" cellspacing="0" cellpadding="0" border="0" style="margin:0 auto 20px auto;">
                <tr>
                  <td align="center" style="border-radius:10px;background-color:#1B4568;">
                    <a href="$safeLoginUrl" target="_blank" rel="noopener noreferrer"
                       style="display:inline-block;padding:13px 28px;font-size:14px;font-weight:700;color:#FFFFFF;text-decoration:none;border-radius:10px;">
                      Sign In to SecureAttend &rarr;
                    </a>
                  </td>
                </tr>
              </table>

              <p style="margin:0;font-size:12px;line-height:1.5;color:#64748B;text-align:center;">
                Button not working? Copy and open this link in your browser:<br />
                <a href="$safeLoginUrl" style="color:#1B4568;text-decoration:underline;word-break:break-all;">$safeLoginUrl</a>
              </p>
        """.trimIndent()

        return wrapEmailLayout(
            title = "Account Approved — KIET SecureAttend",
            footerNote = "This is an automated notification regarding your account status. If you did not register for this account, please contact your administrator.",
            bodyHtml = bodyHtml
        )
    }

    private fun wrapEmailLayout(title: String, footerNote: String, bodyHtml: String): String {
        val portalBase = props.email.portalUrl.trim().trimEnd('/')
        val safeLogoUrl = esc("$portalBase/icons/Icon-192.png")
        val year = Year.now().value
        return """
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>${esc(title)}</title>
</head>
<body style="margin:0;padding:0;background-color:#F6F8FC;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;color:#0F172A;">
  <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="background-color:#F6F8FC;padding:28px 14px;">
    <tr>
      <td align="center">
        <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="max-width:580px;background-color:#FFFFFF;border:1px solid #E6ECF5;border-radius:16px;overflow:hidden;box-shadow:0 6px 24px rgba(15,23,42,0.06);">
          <!-- KIET Navy Header -->
          <tr>
            <td style="background-color:#1B4568;background-image:linear-gradient(135deg,#1B4568 0%,#0B2033 100%);padding:26px 32px;">
              <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0">
                <tr>
                  <td style="width:48px;vertical-align:middle;">
                    <img src="$safeLogoUrl" alt="KIET SecureAttend" width="42" height="42" style="display:block;border-radius:10px;background-color:#FFFFFF;padding:3px;" />
                  </td>
                  <td style="padding-left:14px;vertical-align:middle;">
                    <div style="font-size:19px;font-weight:800;color:#FFFFFF;letter-spacing:-0.2px;">KIET SecureAttend</div>
                    <div style="font-size:12px;color:#E2E8F0;margin-top:2px;">Institutional Attendance Portal</div>
                  </td>
                </tr>
              </table>
            </td>
          </tr>
          <!-- Saffron Accent Strip -->
          <tr>
            <td style="height:4px;background-color:#F36621;font-size:0;line-height:0;">&nbsp;</td>
          </tr>
          <!-- Main Content -->
          <tr>
            <td style="padding:30px 32px 24px 32px;">
              $bodyHtml
            </td>
          </tr>
          <!-- Footer -->
          <tr>
            <td style="background-color:#F8FAFD;border-top:1px solid #E6ECF5;padding:18px 32px;text-align:center;">
              <p style="margin:0 0 4px 0;font-size:12px;font-weight:700;color:#1B4568;">
                KIET Deemed to be University &bull; SecureAttend
              </p>
              <p style="margin:0;font-size:11px;line-height:1.5;color:#64748B;">
                &copy; $year KIET SecureAttend. ${esc(footerNote)}
              </p>
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>
        """.trimIndent()
    }

    internal fun buildAccountApprovedText(user: User): String {
        val roleLabel = when (user.role) {
            UserRole.STUDENT -> "Student"
            UserRole.FACULTY -> "Faculty"
            UserRole.ADMIN -> "Administrator"
        }
        val loginUrl = "${props.email.portalUrl.trim().trimEnd('/')}/login"
        val steps = if (user.role == UserRole.FACULTY) {
            """
            1. Sign in with your approved email/username and password.
            2. View your assigned courses and enrolled students on the dashboard.
            3. Start live attendance sessions and review flagged check-ins anytime.
            """.trimIndent()
        } else {
            """
            1. Sign in to the web portal or mobile app with your approved email/username and password.
            2. Open Setup to enroll your face profile and bind your device.
            3. Scan the live classroom QR code during lectures to record verified attendance.
            """.trimIndent()
        }
        return """
            KIET SecureAttend — Account Approved

            Hello ${user.fullName},

            Your KIET SecureAttend $roleLabel account (${user.email}) has been approved by the administrator and is now active.

            Getting Started:
            $steps

            Sign in here: $loginUrl

            — KIET SecureAttend Institutional Attendance Portal
        """.trimIndent()
    }

    private fun buildAccountSummaryRows(
        user: User,
        safeName: String,
        safeEmail: String,
        safeRole: String
    ): List<Pair<String, String>> {
        val detailRows = mutableListOf<Pair<String, String>>()
        detailRows += "Full Name" to safeName
        detailRows += "Email Address" to safeEmail
        user.username?.takeIf { it.isNotBlank() }?.let {
            detailRows += "Username" to "@${esc(it)}"
        }
        detailRows += "Account Role" to safeRole
        user.branch?.takeIf { it.isNotBlank() }?.let {
            detailRows += (if (user.role == UserRole.FACULTY) "Department" else "Branch") to esc(it)
        }
        if (user.role == UserRole.STUDENT) {
            user.rollNo?.takeIf { it.isNotBlank() }?.let {
                detailRows += "University Roll No" to esc(it)
            }
            val termParts = listOfNotNull(
                user.year?.let { "Year $it" },
                user.semester?.let { "Semester $it" },
                user.section?.takeIf { it.isNotBlank() }?.let { "Sec ${esc(it)}" }
            )
            if (termParts.isNotEmpty()) {
                detailRows += "Academic Term" to termParts.joinToString(" &bull; ")
            }
        } else if (user.role == UserRole.FACULTY) {
            user.employeeId?.takeIf { it.isNotBlank() }?.let {
                detailRows += "Employee ID" to esc(it)
            }
        }
        return detailRows
    }

    private fun renderSummaryRowsHtml(detailRows: List<Pair<String, String>>): String =
        detailRows.joinToString("\n") { (label, value) ->
            """
            <tr>
              <td style="padding:8px 0;font-size:13px;color:#64748B;width:42%;border-bottom:1px solid #E6ECF5;">$label</td>
              <td style="padding:8px 0;font-size:13px;color:#0F172A;font-weight:600;border-bottom:1px solid #E6ECF5;text-align:right;">$value</td>
            </tr>
            """.trimIndent()
        }

    private fun esc(value: String): String = HtmlUtils.htmlEscape(value)
}
