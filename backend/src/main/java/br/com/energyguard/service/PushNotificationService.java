package br.com.energyguard.service;

import br.com.energyguard.domain.Room;
import com.google.auth.oauth2.GoogleCredentials;
import com.google.firebase.FirebaseApp;
import com.google.firebase.FirebaseOptions;
import com.google.firebase.messaging.AndroidConfig;
import com.google.firebase.messaging.AndroidNotification;
import com.google.firebase.messaging.FirebaseMessaging;
import com.google.firebase.messaging.Message;
import com.google.firebase.messaging.MulticastMessage;
import com.google.firebase.messaging.Notification;
import jakarta.annotation.PostConstruct;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import java.io.FileInputStream;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;

@Slf4j
@Service
public class PushNotificationService {

    public static final String ALERTS_TOPIC = "energy-guard-alerts";

    @Value("${firebase.credentials-path:firebase-service-account.json}")
    private String credentialsPath;

    private final Set<String> registeredTokens = ConcurrentHashMap.newKeySet();
    private volatile boolean firebaseReady = false;

    @PostConstruct
    public void init() {
        try {
            if (!FirebaseApp.getApps().isEmpty()) {
                firebaseReady = true;
                return;
            }

            InputStream serviceAccountStream = resolveCredentialsStream();
            if (serviceAccountStream == null) {
                log.info("Firebase não configurado ({} não encontrado). Push notifications em modo log.", credentialsPath);
                return;
            }

            try (InputStream stream = serviceAccountStream) {
                FirebaseOptions options = FirebaseOptions.builder()
                        .setCredentials(GoogleCredentials.fromStream(stream))
                        .build();
                FirebaseApp.initializeApp(options);
                firebaseReady = true;
                log.info("Firebase Admin SDK inicializado com sucesso para notificações push.");
            }
        } catch (Exception e) {
            log.warn("Falha ao inicializar Firebase Admin SDK: {}", e.getMessage());
        }
    }

    private InputStream resolveCredentialsStream() {
        try {
            if (credentialsPath != null && !credentialsPath.isBlank()) {
                Path path = Path.of(credentialsPath);
                if (Files.exists(path)) {
                    return new FileInputStream(path.toFile());
                }
                InputStream resource = getClass().getClassLoader().getResourceAsStream(credentialsPath);
                if (resource != null) {
                    return resource;
                }
            }
        } catch (Exception e) {
            log.debug("Erro ao localizar credenciais Firebase: {}", e.getMessage());
        }
        return null;
    }

    public void registerToken(String token) {
        if (token != null && !token.isBlank()) {
            registeredTokens.add(token.trim());
            log.info("Token FCM registrado para notificações (total: {}).", registeredTokens.size());
        }
    }

    public void sendWasteAlert(Room room) {
        String title = "Alerta de Desperdício: " + room.getName();
        String body = "Sala vazia detectada com ar-condicionado ligado.";

        if (!firebaseReady) {
            log.info("[PUSH SIMULADO] {} - {}", title, body);
            return;
        }

        Notification notification = Notification.builder()
                .setTitle(title)
                .setBody(body)
                .build();

        AndroidConfig androidConfig = AndroidConfig.builder()
                .setPriority(AndroidConfig.Priority.HIGH)
                .setNotification(AndroidNotification.builder()
                        .setChannelId("energy_guard_alerts")
                        .build())
                .build();

        try {
            Message topicMessage = Message.builder()
                    .setTopic(ALERTS_TOPIC)
                    .setNotification(notification)
                    .setAndroidConfig(androidConfig)
                    .putData("roomId", room.getId() != null ? room.getId().toString() : "")
                    .putData("roomName", room.getName())
                    .putData("deviceId", room.getDeviceId() != null ? room.getDeviceId() : "")
                    .build();
            FirebaseMessaging.getInstance().send(topicMessage);

            if (!registeredTokens.isEmpty()) {
                MulticastMessage multicast = MulticastMessage.builder()
                        .addAllTokens(registeredTokens)
                        .setNotification(notification)
                        .setAndroidConfig(androidConfig)
                        .putData("roomId", room.getId() != null ? room.getId().toString() : "")
                        .build();
                FirebaseMessaging.getInstance().sendEachForMulticast(multicast);
            }
        } catch (Exception e) {
            log.warn("Erro ao enviar notificação push FCM para sala {}: {}", room.getName(), e.getMessage());
        }
    }
}
