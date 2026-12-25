package com.secureattend.config

import com.fasterxml.jackson.databind.ObjectMapper
import com.secureattend.auth.JwtAuthenticationFilter
import jakarta.servlet.http.HttpServletResponse
import org.springframework.beans.factory.annotation.Value
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Configuration
import org.springframework.http.HttpMethod
import org.springframework.http.MediaType
import org.springframework.security.authentication.AuthenticationManager
import org.springframework.security.config.annotation.authentication.configuration.AuthenticationConfiguration
import org.springframework.security.config.annotation.method.configuration.EnableMethodSecurity
import org.springframework.security.config.annotation.web.builders.HttpSecurity
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity
import org.springframework.security.config.http.SessionCreationPolicy
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder
import org.springframework.security.crypto.password.PasswordEncoder
import org.springframework.security.web.SecurityFilterChain
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter
import org.springframework.web.cors.CorsConfiguration
import org.springframework.web.cors.CorsConfigurationSource
import org.springframework.web.cors.UrlBasedCorsConfigurationSource

@Configuration
@EnableWebSecurity
@EnableMethodSecurity(prePostEnabled = true)
class SecurityConfig(
    private val jwtAuthenticationFilter: JwtAuthenticationFilter,
    private val props: SecureAttendProperties,
    private val objectMapper: ObjectMapper,
    @Value("\${spring.h2.console.enabled:false}") private val h2ConsoleEnabled: Boolean
) {

    @Bean
    fun securityFilterChain(http: HttpSecurity): SecurityFilterChain {
        http
            .cors { it.configurationSource(corsConfigurationSource()) }
            .csrf { it.disable() }
            .sessionManagement { it.sessionCreationPolicy(SessionCreationPolicy.STATELESS) }
            .authorizeHttpRequests { auth ->
                auth
                    // Health & Auth endpoints
                    .requestMatchers("/actuator/health", "/actuator/health/**").permitAll()
                    .requestMatchers(
                        "/api/auth/login",
                        "/api/auth/register",
                        "/api/auth/refresh",
                        "/api/auth/forgot-password",
                        "/api/auth/reset-password"
                    ).permitAll()
                    .requestMatchers("/api/auth/me").authenticated()
                    // WebSocket handshake endpoint (STOMP frames authenticated in WebSocketConfig channel interceptor)
                    .requestMatchers("/ws/**").permitAll()

                if (h2ConsoleEnabled) {
                    auth.requestMatchers("/h2-console/**").permitAll()
                }

                auth
                    // Restricted enrollment & scan face photo routes (Faculty/Admin only)
                    .requestMatchers(HttpMethod.GET, "/api/enrollment/student/*/face-image").hasAnyRole("FACULTY", "ADMIN")
                    .requestMatchers(HttpMethod.GET, "/api/scan/*/face-image").hasAnyRole("FACULTY", "ADMIN")
                    // Enrollment & Scan for students/faculty/admin
                    .requestMatchers("/api/enrollment/**").hasAnyRole("STUDENT", "FACULTY", "ADMIN")
                    .requestMatchers("/api/scan/**").hasAnyRole("STUDENT", "FACULTY", "ADMIN")
                    // Sessions & Review for faculty/admin
                    .requestMatchers(HttpMethod.POST, "/api/sessions").hasAnyRole("FACULTY", "ADMIN")
                    .requestMatchers(HttpMethod.PATCH, "/api/sessions/*/close").hasAnyRole("FACULTY", "ADMIN")
                    .requestMatchers("/api/sessions/**").hasAnyRole("FACULTY", "ADMIN")
                    .requestMatchers("/api/review/**").hasAnyRole("FACULTY", "ADMIN")
                    .requestMatchers("/api/faculty/**").hasAnyRole("FACULTY", "ADMIN")
                    // Course list readable by Faculty/Admin, rest of Admin strictly ADMIN
                    .requestMatchers(HttpMethod.GET, "/api/admin/courses", "/api/admin/courses/**").hasAnyRole("FACULTY", "ADMIN")
                    .requestMatchers("/api/admin/**").hasRole("ADMIN")
                    .anyRequest().authenticated()
            }
            .addFilterBefore(jwtAuthenticationFilter, UsernamePasswordAuthenticationFilter::class.java)
            .exceptionHandling { ex ->
                ex.authenticationEntryPoint { request, response, _ ->
                    response.status = HttpServletResponse.SC_UNAUTHORIZED
                    response.contentType = MediaType.APPLICATION_JSON_VALUE
                    response.characterEncoding = "UTF-8"
                    response.writer.write(
                        objectMapper.writeValueAsString(
                            mapOf(
                                "error" to "UNAUTHORIZED",
                                "message" to "Authentication required or session expired. Please sign in again.",
                                "status" to 401,
                                "path" to request.requestURI
                            )
                        )
                    )
                }
                ex.accessDeniedHandler { request, response, _ ->
                    response.status = HttpServletResponse.SC_FORBIDDEN
                    response.contentType = MediaType.APPLICATION_JSON_VALUE
                    response.characterEncoding = "UTF-8"
                    response.writer.write(
                        objectMapper.writeValueAsString(
                            mapOf(
                                "error" to "FORBIDDEN",
                                "message" to "You do not have permission to perform this action.",
                                "status" to 403,
                                "path" to request.requestURI
                            )
                        )
                    )
                }
            }
            .headers { headers ->
                if (h2ConsoleEnabled) {
                    headers.frameOptions { it.sameOrigin() }
                } else {
                    headers.frameOptions { it.deny() }
                }
            }

        return http.build()
    }

    @Bean
    fun passwordEncoder(): PasswordEncoder = BCryptPasswordEncoder(12)

    @Bean
    fun authenticationManager(config: AuthenticationConfiguration): AuthenticationManager =
        config.authenticationManager

    @Bean
    fun corsConfigurationSource(): CorsConfigurationSource {
        val allowedOrigins = props.cors.originList().ifEmpty { listOf("http://localhost:3000") }
        val configuration = CorsConfiguration().apply {
            allowedOriginPatterns = allowedOrigins
            allowedMethods = listOf("GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS")
            allowedHeaders = listOf("Authorization", "Content-Type", "Accept", "Origin", "X-Requested-With")
            allowCredentials = true
            maxAge = 3600
        }
        return UrlBasedCorsConfigurationSource().apply {
            registerCorsConfiguration("/**", configuration)
        }
    }
}
