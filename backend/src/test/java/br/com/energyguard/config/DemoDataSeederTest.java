package br.com.energyguard.config;

import br.com.energyguard.domain.Room;
import br.com.energyguard.repository.RoomRepository;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

@SpringBootTest
@Transactional
class DemoDataSeederTest {

    @Autowired
    private RoomRepository roomRepository;

    @Test
    void shouldSeedDemoRoomsIdempotently() {
        DemoDataSeeder seeder = new DemoDataSeeder(roomRepository);

        seeder.run();
        List<Room> firstPass = roomRepository.findAll();
        assertThat(firstPass).hasSize(3);
        assertThat(firstPass).allMatch(room -> room.getName().startsWith("[DEMO]"));
        assertThat(firstPass).allMatch(room -> room.getDeviceId().startsWith("DEMO-SIM-"));

        // Segunda execução não deve gerar duplicatas
        seeder.run();
        List<Room> secondPass = roomRepository.findAll();
        assertThat(secondPass).hasSize(3);
    }
}

