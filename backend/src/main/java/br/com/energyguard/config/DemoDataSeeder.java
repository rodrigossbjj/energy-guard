package br.com.energyguard.config;

import br.com.energyguard.domain.Room;
import br.com.energyguard.domain.RoomOccupancyStatus;
import br.com.energyguard.repository.RoomRepository;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.boot.CommandLineRunner;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.List;

/**
 * Popula dados fictícios de demonstração de forma idempotente quando habilitado
 * (padrão no perfil 'local'). Todos os registros são prefixados com [DEMO] e
 * utilizam deviceIds DEMO-SIM-* para não colidir com dispositivos ESP32 reais.
 */
@Slf4j
@Component
@RequiredArgsConstructor
@ConditionalOnProperty(name = "energyguard.demo.seed-enabled", havingValue = "true")
public class DemoDataSeeder implements CommandLineRunner {

    private final RoomRepository roomRepository;

    @Override
    @Transactional
    public void run(String... args) {
        List<Room> demoRooms = List.of(
                Room.builder()
                        .name("[DEMO] Sala de Reunião A (Desperdício)")
                        .deviceId("DEMO-SIM-001")
                        .occupancyStatus(RoomOccupancyStatus.ALERT_DESPERDICIO)
                        .acStatus(true)
                        .targetTemperature(23.0)
                        .lastAbsenceMinutes(18.5)
                        .totalWastedMinutes(47.5)
                        .idleSince(LocalDateTime.now().minusMinutes(18).minusSeconds(30))
                        .build(),
                Room.builder()
                        .name("[DEMO] Laboratório IoT (Ocupada)")
                        .deviceId("DEMO-SIM-002")
                        .occupancyStatus(RoomOccupancyStatus.OCCUPIED)
                        .acStatus(true)
                        .targetTemperature(22.0)
                        .lastAbsenceMinutes(4.0)
                        .totalWastedMinutes(12.0)
                        .build(),
                Room.builder()
                        .name("[DEMO] Auditório Central (Livre)")
                        .deviceId("DEMO-SIM-003")
                        .occupancyStatus(RoomOccupancyStatus.EMPTY)
                        .acStatus(false)
                        .targetTemperature(24.0)
                        .lastAbsenceMinutes(8.5)
                        .totalWastedMinutes(8.5)
                        .idleSince(LocalDateTime.now().minusMinutes(8).minusSeconds(30))
                        .build()
        );

        int inserted = 0;
        for (Room demo : demoRooms) {
            boolean existsByName = roomRepository.existsByName(demo.getName());
            boolean existsByDevice = demo.getDeviceId() != null && roomRepository.existsByDeviceId(demo.getDeviceId());
            if (!existsByName && !existsByDevice) {
                roomRepository.save(demo);
                inserted++;
            }
        }

        if (inserted > 0) {
            log.info("[DEMO SEED] {} sala(s) de demonstração criada(s) com sucesso.", inserted);
        } else {
            log.info("[DEMO SEED] Salas de demonstração já existentes; nenhuma duplicata criada.");
        }
    }
}

