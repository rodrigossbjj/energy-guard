package br.com.energyguard.service;

import br.com.energyguard.domain.Room;
import br.com.energyguard.domain.RoomOccupancyStatus;
import br.com.energyguard.dto.DashboardSummaryDTO;
import br.com.energyguard.dto.RoomResponseDTO;
import br.com.energyguard.repository.RoomRepository;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.List;

@Service
@RequiredArgsConstructor
public class DashboardService {

    private final RoomRepository roomRepository;

    @Transactional(readOnly = true)
    public DashboardSummaryDTO getDashboardSummary() {
        List<Room> allRooms = roomRepository.findAll();

        long totalRooms = allRooms.size();
        long roomsOccupied = allRooms.stream()
                .filter(r -> r.getOccupancyStatus() == RoomOccupancyStatus.OCCUPIED)
                .count();

        long roomsInAlert = allRooms.stream()
                .filter(r -> r.getOccupancyStatus() == RoomOccupancyStatus.ALERT_DESPERDICIO)
                .count();

        long roomsEmpty = totalRooms - roomsOccupied - roomsInAlert;

        long acOnCount = allRooms.stream()
                .filter(r -> Boolean.TRUE.equals(r.getAcStatus()))
                .count();

        // Salas desperdiçando energia: AC ligado e sala sem ocupação (EMPTY ou ALERT_DESPERDICIO)
        long wastingAcCount = allRooms.stream()
                .filter(r -> Boolean.TRUE.equals(r.getAcStatus()) && r.getOccupancyStatus() != RoomOccupancyStatus.OCCUPIED)
                .count();

        double rawTotalWastedMinutes = allRooms.stream()
                .mapToDouble(r -> r.getTotalWastedMinutes() != null ? r.getTotalWastedMinutes() : 0.0)
                .sum();

        double totalWastedMinutes = BigDecimal.valueOf(rawTotalWastedMinutes)
                .setScale(2, RoundingMode.HALF_UP)
                .doubleValue();

        List<RoomResponseDTO> alertRooms = allRooms.stream()
                .filter(r -> r.getOccupancyStatus() == RoomOccupancyStatus.ALERT_DESPERDICIO)
                .map(this::toRoomResponseDTO)
                .toList();

        return DashboardSummaryDTO.builder()
                .totalRooms(totalRooms)
                .roomsOccupied(roomsOccupied)
                .roomsEmpty(roomsEmpty)
                .roomsInAlert(roomsInAlert)
                .acOnCount(acOnCount)
                .wastingAcCount(wastingAcCount)
                .totalWastedMinutes(totalWastedMinutes)
                .alertRooms(alertRooms)
                .build();
    }

    private RoomResponseDTO toRoomResponseDTO(Room room) {
        return RoomResponseDTO.builder()
                .id(room.getId())
                .name(room.getName())
                .deviceId(room.getDeviceId())
                .occupancyStatus(room.getOccupancyStatus())
                .acStatus(room.getAcStatus())
                .targetTemperature(room.getTargetTemperature())
                .lastAbsenceMinutes(room.getLastAbsenceMinutes())
                .totalWastedMinutes(room.getTotalWastedMinutes())
                .idleSince(room.getIdleSince())
                .createdAt(room.getCreatedAt())
                .updatedAt(room.getUpdatedAt())
                .build();
    }
}
