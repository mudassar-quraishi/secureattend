package com.secureattend.config

import org.springframework.boot.context.properties.EnableConfigurationProperties
import org.springframework.context.annotation.Bean
import org.springframework.context.annotation.Configuration
import org.springframework.web.reactive.function.client.ExchangeStrategies
import org.springframework.web.reactive.function.client.WebClient

@Configuration
@EnableConfigurationProperties(SecureAttendProperties::class)
class AppConfig(
    private val properties: SecureAttendProperties
) {

    @Bean
    fun mlServiceWebClient(): WebClient {
        val strategies = ExchangeStrategies.builder()
            .codecs { it.defaultCodecs().maxInMemorySize(16 * 1024 * 1024) }
            .build()

        return WebClient.builder()
            .baseUrl(properties.mlService.baseUrl)
            .defaultHeader("X-Internal-API-Key", properties.mlService.apiKey)
            .exchangeStrategies(strategies)
            .build()
    }
}
