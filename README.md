# Energy Guard

Repositório do sistema **Energy Guard** — Plataforma IoT de ponta a ponta para monitoramento de ocupação, detecção de ociosidade e prevenção remota de desperdício energético em ambientes climatizados.

Desenvolvido no **Instituto Federal de Educação, Ciência e Tecnologia do Ceará (IFCE)** (Disciplina de Microcontroladores), o projeto integra firmware embarcado em **ESP32** (ESP-IDF / FreeRTOS / NimBLE), backend em **Spring Boot** (Java 21) com **PostgreSQL** e **Firebase Cloud Messaging (FCM)**, e aplicativo móvel em **Flutter**.

> Relatório final completo disponível em [docs/relatorio-final.pdf](docs/relatorio-final.pdf).

---

## Sumário

- [Visão Geral](#visão-geral)
- [Stack Tecnológica](#stack-tecnológica)
- [Arquitetura em Três Camadas](#arquitetura-em-três-camadas)
- [Mapeamento de Hardware (ESP32)](#mapeamento-de-hardware-esp32)
- [Provisionamento BLE (GATT `0xFF00`)](#provisionamento-ble-gatt-0xff00)
- [Modelo de Dados e Estados](#modelo-de-dados-e-estados)
- [Principais Endpoints da API](#principais-endpoints-da-api)
- [Configuração e Execução Local](#configuração-e-execução-local)
- [Testes Automatizados e Validação](#testes-automatizados-e-validação)
- [Estrutura do Repositório](#estrutura-do-repositório)

---

## Visão Geral

O **Energy Guard** identifica situações em que equipamentos de ar-condicionado permanecem ligados em salas sem ocupação humana, sem necessidade de intervenção elétrica direta na alimentação dos aparelhos:

- **Camada de Borda (ESP32):** Lê presença (PIR HC-SR501) e temperatura/umidade (DHT22) em núcleo dedicado (`Core 1`, 50 Hz), sinaliza localmente por LEDs, cronometra o tempo exato de ausência com ar ligado via `esp_timer_get_time()` e envia telemetria JSON de forma assíncrona via fila FreeRTOS (`Core 0`). O provisionamento Wi-Fi e de temperatura de referência é feito em campo via Bluetooth Low Energy (BLE) com persistência em NVS.
- **Camada de Serviços (Spring Boot + PostgreSQL):** Processa `POST /api/v1/telemetry`, mantém o estado de cada sala (`OCCUPIED`, `EMPTY`, `ALERT_DESPERDICIO`), acumula `lastAbsenceMinutes` e `totalWastedMinutes`, gerencia portabilidade de dispositivos e dispara notificações push via **Firebase Cloud Messaging (FCM)** na transição para alerta.
- **Camada de Apresentação (Flutter):** Exibe Dashboard em tempo real (polling a cada 4s), lista de salas com tempo ocioso e badges de alerta, assistente de provisionamento BLE integrado ao cadastro (com detecção de portabilidade) e tela de perfil/gestão do ambiente.

---

## Stack Tecnológica

| Camada | Tecnologia | Uso |
|---|---|---|
| Firmware | C (ESP-IDF) + FreeRTOS + NimBLE | Leitura de sensores, timer de alta precisão, fila HTTP e GATT BLE |
| Sensores / Atuadores | DHT22, PIR HC-SR501, LEDs D26/D27, Botão | Aquisição ambiental, sinalização local e modo de configuração |
| Backend | Java 21 + Spring Boot 3.3.4 | API REST, regras de telemetria, portabilidade e push FCM |
| Banco de Dados | PostgreSQL 16 + Spring Data JPA | Persistência das salas e métricas acumuladas de ociosidade |
| Notificações | Firebase Admin SDK / FCM | Alertas push na transição para `ALERT_DESPERDICIO` |
| Mobile | Flutter 3.x (Dart 3.x) | Dashboard em tempo real, gestão de salas e provisionamento BLE |
| Infraestrutura | Docker & Docker Compose | Banco PostgreSQL local |

---

## Arquitetura em Três Camadas

![Arquitetura em Três Camadas do Energy Guard](docs/arquitetura-sistema.png)

---

## Mapeamento de Hardware (ESP32)

| Componente | Pino ESP32 | Modo / Interface | Função no Sistema |
|---|---|---|---|
| **DHT22** | `GPIO 4` | Entrada/Saída (Single-wire) | Leitura periódica de temperatura e umidade (2 s) |
| **PIR HC-SR501** | `GPIO 18` | Entrada digital (`PULLDOWN`) | Detecção de presença humana no ambiente |
| **Botão de Configuração** | `GPIO 34` | Entrada digital (resistor externo) | Limpa credenciais Wi-Fi e ativa modo BLE |
| **LED Vermelho (D27)** | `GPIO 27` | Saída digital | Sinalização local de condição de desperdício |
| **LED Verde (D26)** | `GPIO 26` | Saída digital | Sinalização local de operação normal |

---

## Provisionamento BLE (GATT `0xFF00`)

| UUID | Característica | Operação | Descrição / Valores |
|---|---|---|---|
| `0xFF01` | Device ID | `Read` | Identificador único do ESP32 no formato `EG-XXXXXX` |
| `0xFF02` | Wi-Fi SSID | `Write` | Nome da rede Wi-Fi enviada pelo aplicativo |
| `0xFF03` | Wi-Fi Password | `Write` | Senha da rede Wi-Fi enviada pelo aplicativo |
| `0xFF04` | Wi-Fi Status | `Read` / `Notify` | `0` = Aguardando, `1` = Conectando, `2` = Sucesso, `3` = Erro |

---

## Modelo de Dados e Estados

A entidade `Room` (`rooms` no PostgreSQL) armazena o estado atual e o histórico acumulado de cada ambiente monitorado:

- **Campos principais:** `id` (UUID), `name`, `deviceId` (único), `occupancyStatus`, `acStatus`, `targetTemperature`, `lastAbsenceMinutes`, `totalWastedMinutes`, `createdAt`, `updatedAt`.
- **Enum `RoomOccupancyStatus`:** `OCCUPIED`, `EMPTY`, `ALERT_DESPERDICIO`.

---

## Principais Endpoints da API

Base path: `/api/v1`

| Método | Rota | Finalidade |
|---|---|---|
| `POST` | `/api/v1/telemetry` | Recebe telemetria do ESP32, atualiza métricas e dispara alerta FCM |
| `GET` | `/api/v1/dashboard/summary` | Retorna indicadores consolidados e `totalWastedMinutes` global |
| `GET` / `POST` / `PUT` / `DELETE` | `/api/v1/rooms` | CRUD de salas monitoradas |
| `POST` | `/api/v1/rooms/{id}/unlink-device` | Desvincula o `deviceId` da sala para manutenção/realocação |
| `POST` | `/api/v1/rooms/{id}/reset-metrics` | Zera `lastAbsenceMinutes` e `totalWastedMinutes` da sala |
| `POST` | `/api/v1/rooms/reset-metrics` | Zera métricas de ociosidade em lote para todas as salas |
| `PATCH` | `/api/v1/rooms/batch-temperature` | Padroniza `targetTemperature` em todas as salas |
| `POST` | `/api/v1/notifications/tokens` | Registra token FCM do aplicativo móvel |

---

## Configuração e Execução Local

### 1. Subir o PostgreSQL via Docker

```bash
docker compose up -d
```

O banco sobe na porta `5432` (`energyguard`, usuário `postgres`, senha `postgres`).

### 2. Executar o Backend (Spring Boot)

Para rodar em desenvolvimento local sem Keycloak e com dados iniciais de demonstração (`DemoDataSeeder`):

```bash
cd backend
./mvnw spring-boot:run -Dspring-boot.run.profiles=local
```

A API ficará disponível em `http://localhost:8081`.

### 3. Compilar e Gravar o Firmware (ESP32)

```bash
cd firmware
./run.sh /dev/ttyUSB0
```

*(No macOS/Windows, substitua `/dev/ttyUSB0` pela porta serial correspondente, ex.: `/dev/cu.usbserial-*` ou `COM3`.)*

### 4. Executar o Aplicativo Mobile (Flutter)

```bash
cd mobile
flutter pub get
flutter run --dart-define=BACKEND_HOST=localhost
```

*(Em dispositivo físico na rede local, informe o IP da máquina em **Meu Perfil** dentro do app ou via `--dart-define=BACKEND_HOST=<IP_LOCAL>`.)*

### Simulação de Telemetria via `curl`

```bash
curl -X POST http://localhost:8081/api/v1/telemetry \
  -H "Content-Type: application/json" \
  -d '{
    "deviceId": "EG-03472C",
    "occupancyStatus": "ALERT_DESPERDICIO",
    "acStatus": true,
    "currentTemperature": 21.5,
    "targetTemperature": 23.0,
    "wasteDetected": true,
    "absenceDurationMinutes": 0.0
  }'
```

---

## Testes Automatizados e Validação

- **Backend (`./mvnw test`):** 35 testes unitários e de integração (JUnit 5 / MockMvc) passando sem falhas.
- **Mobile (`flutter analyze lib test` e `flutter test`):** análise estática sem alertas e teste de widget aprovado.

---

## Estrutura do Repositório

```text
energy-guard/
├── backend/              # API REST em Spring Boot 3.3 (Java 21)
├── firmware/             # Firmware C para ESP32 (ESP-IDF / FreeRTOS / NimBLE)
├── mobile/               # Aplicativo móvel em Flutter (Dart)
├── docs/                 # Relatório final (MD/PDF), circuito e evidências visuais
├── scripts/              # Scripts auxiliares de apresentação
├── docker-compose.yml    # Infraestrutura PostgreSQL
└── README.md             # Documentação principal do repositório
```
