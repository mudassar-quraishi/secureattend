package com.secureattend.config

import com.secureattend.auth.JwtService
import com.secureattend.common.entity.UserRole
import com.secureattend.common.entity.UserStatus
import com.secureattend.common.exception.ForbiddenException
import com.secureattend.common.repository.CourseRepository
import com.secureattend.common.repository.SessionRepository
import com.secureattend.common.repository.UserRepository
import org.slf4j.LoggerFactory
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Configuration
import org.springframework.messaging.Message
import org.springframework.messaging.MessageChannel
import org.springframework.messaging.simp.config.ChannelRegistration
import org.springframework.messaging.simp.config.MessageBrokerRegistry
import org.springframework.messaging.simp.stomp.StompCommand
import org.springframework.messaging.simp.stomp.StompHeaderAccessor
import org.springframework.messaging.support.ChannelInterceptor
import org.springframework.messaging.support.MessageBuilder
import org.springframework.messaging.support.MessageHeaderAccessor
import org.springframework.scheduling.TaskScheduler
import org.springframework.scheduling.concurrent.ThreadPoolTaskScheduler
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken
import org.springframework.security.core.authority.SimpleGrantedAuthority
import org.springframework.web.socket.config.annotation.EnableWebSocketMessageBroker
import org.springframework.web.socket.config.annotation.StompEndpointRegistry
import org.springframework.web.socket.config.annotation.WebSocketMessageBrokerConfigurer
import java.util.UUID

@Configuration
@EnableWebSocketMessageBroker
class WebSocketConfig(
    private val props: SecureAttendProperties,
    private val jwtService: JwtService,
    private val userRepository: UserRepository,
    private val sessionRepository: SessionRepository,
    private val courseRepository: CourseRepository
) : WebSocketMessageBrokerConfigurer {

    private val log = LoggerFactory.getLogger(javaClass)

    @Bean
    fun stompBrokerTaskScheduler(): TaskScheduler {
        return ThreadPoolTaskScheduler().apply {
            poolSize = 2
            setThreadNamePrefix("ws-heartbeat-")
            initialize()
        }
    }

    override fun configureMessageBroker(registry: MessageBrokerRegistry) {
        registry.enableSimpleBroker("/topic")
            .setHeartbeatValue(longArrayOf(15000, 15000))
            .setTaskScheduler(stompBrokerTaskScheduler())
        registry.setApplicationDestinationPrefixes("/app")
    }

    override fun registerStompEndpoints(registry: StompEndpointRegistry) {
        val origins = props.cors.originList().ifEmpty { listOf("http://localhost:3000") }.toTypedArray()

        registry.addEndpoint("/ws")
            .setAllowedOriginPatterns(*origins)

        registry.addEndpoint("/ws")
            .setAllowedOriginPatterns(*origins)
            .withSockJS()
    }

    override fun configureClientInboundChannel(registration: ChannelRegistration) {
        registration.interceptors(object : ChannelInterceptor {
            override fun preSend(message: Message<*>, channel: MessageChannel): Message<*> {
                val accessor = MessageHeaderAccessor.getAccessor(message, StompHeaderAccessor::class.java)
                    ?: return message

                if (accessor.command == StompCommand.CONNECT) {
                    val authHeader = accessor.getFirstNativeHeader("Authorization")
                        ?: accessor.getFirstNativeHeader("authorization")
                    if (authHeader.isNullOrBlank() || !authHeader.startsWith("Bearer ")) {
                        throw ForbiddenException("Missing WebSocket authorization token")
                    }

                    val token = authHeader.substring(7)
                    val claims = jwtService.validateToken(token)
                    if (claims == null || jwtService.isRefreshToken(claims)) {
                        throw ForbiddenException("Invalid WebSocket authorization token")
                    }

                    val userId = try { UUID.fromString(claims.subject) } catch (_: Exception) { null }
                        ?: throw ForbiddenException("Invalid WebSocket subject")
                    val user = userRepository.findById(userId).orElse(null)
                    if (user == null || user.status != UserStatus.ACTIVE) {
                        throw ForbiddenException("User account is not active")
                    }

                    val authorities = listOf(SimpleGrantedAuthority("ROLE_${user.role.name}"))
                    val auth = UsernamePasswordAuthenticationToken(userId.toString(), null, authorities)
                    log.debug("Authenticated STOMP CONNECT for user {} ({})", user.id, user.role)
                    if (accessor.isMutable) {
                        accessor.user = auth
                        return message
                    } else {
                        val mutable = StompHeaderAccessor.wrap(message)
                        mutable.user = auth
                        return MessageBuilder.createMessage(message.payload, mutable.messageHeaders)
                    }
                }

                if (accessor.command == StompCommand.SUBSCRIBE) {
                    val principal = accessor.user as? UsernamePasswordAuthenticationToken
                        ?: throw ForbiddenException("Unauthenticated STOMP subscribe")
                    val isAdmin = principal.authorities.any { it.authority == "ROLE_ADMIN" }
                    val isFaculty = principal.authorities.any { it.authority == "ROLE_FACULTY" }

                    if (!isAdmin && !isFaculty) {
                        throw ForbiddenException("Only faculty or admins may subscribe to session feeds")
                    }

                    val destination = accessor.destination ?: ""
                    val sessionMatch = Regex("^/topic/session/([0-9a-fA-F\\-]+)/(qr|attendance)$").find(destination)
                    if (sessionMatch != null && !isAdmin) {
                        val sessionId = UUID.fromString(sessionMatch.groupValues[1])
                        val requesterId = UUID.fromString(principal.name)
                        val session = sessionRepository.findById(sessionId).orElse(null)
                        val course = session?.let { courseRepository.findById(it.courseId).orElse(null) }
                        if (session == null || (session.facultyId != requesterId && course?.facultyId != requesterId)) {
                            throw ForbiddenException("Cannot subscribe to another faculty member's session")
                        }
                    }
                }

                return message
            }
        })
    }
}
