import 'dart:async';
import 'package:flutter/material.dart';
import '../models/room_model.dart';
import '../services/room_service.dart';
import '../utils/duration_formatter.dart';
import 'room_form_screen.dart';

class RoomListScreen extends StatefulWidget {
  const RoomListScreen({super.key});

  @override
  State<RoomListScreen> createState() => _RoomListScreenState();
}

class _RoomListScreenState extends State<RoomListScreen> {
  final RoomService _roomService = RoomService();
  late Future<List<RoomModel>> _roomsFuture;
  Timer? _pollingTimer;

  @override
  void initState() {
    super.initState();
    _refreshRooms();
    _pollingTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted) {
        setState(() {
          _roomsFuture = _roomService.getRooms();
        });
      }
    });
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }

  void _refreshRooms() {
    setState(() {
      _roomsFuture = _roomService.getRooms();
    });
  }

  Future<void> _deleteRoom(RoomModel room) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Excluir sala'),
        content: Text('Deseja excluir "${room.name}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _roomService.deleteRoom(room.id);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Sala excluída'),
              backgroundColor: Colors.teal.shade700,
              behavior: SnackBarBehavior.floating,
            ),
          );
          _refreshRooms();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Erro ao excluir: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'OCCUPIED':
        return Colors.teal.shade700;
      case 'ALERT_DESPERDICIO':
        return Colors.orange.shade800;
      case 'EMPTY':
      default:
        return Colors.grey.shade600;
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'OCCUPIED':
        return 'Ocupada';
      case 'ALERT_DESPERDICIO':
        return 'Alerta';
      case 'EMPTY':
      default:
        return 'Vazia';
    }
  }

  String _getStatusBadgeText(RoomModel room) {
    final baseText = _getStatusText(room.occupancyStatus);
    if (room.occupancyStatus == 'OCCUPIED') {
      return baseText;
    }

    final since = room.idleSince ?? room.updatedAt;
    if (since == null) return baseText;

    final elapsed = DateTime.now().difference(since);
    if (elapsed.isNegative) return baseText;

    final durationText = formatDurationFromMinutes(elapsed.inSeconds / 60.0);
    return '$baseText • $durationText';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Salas', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
        backgroundColor: const Color(0xFF1E1B4B),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _refreshRooms,
            tooltip: 'Atualizar',
          ),
        ],
      ),
      body: FutureBuilder<List<RoomModel>>(
        future: _roomsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError && !snapshot.hasData) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.cloud_off_outlined, size: 48, color: Colors.indigo),
                    const SizedBox(height: 12),
                    Text('Sem conexão com o servidor:\n${snapshot.error}', textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1E1B4B),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _refreshRooms,
                      child: const Text('Tentar novamente'),
                    ),
                  ],
                ),
              ),
            );
          }

          final rooms = snapshot.data ?? [];
          if (rooms.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.meeting_room_outlined, size: 56, color: Colors.indigo),
                  SizedBox(height: 12),
                  Text('Nenhuma sala cadastrada', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                  SizedBox(height: 6),
                  Text('Toque em + para adicionar', style: TextStyle(color: Colors.black54)),
                ],
              ),
            );
          }

          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: RefreshIndicator(
                onRefresh: () async => _refreshRooms(),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                  itemCount: rooms.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final room = rooms[index];
                    final statusColor = _getStatusColor(room.occupancyStatus);
                    final isAlert = room.occupancyStatus == 'ALERT_DESPERDICIO';

                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isAlert ? Colors.orange.shade300 : Colors.grey.shade200,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: room.acStatus ? Colors.indigo.shade50 : Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              room.acStatus ? Icons.ac_unit : Icons.power_off_outlined,
                              color: room.acStatus ? Colors.indigo.shade700 : Colors.grey.shade500,
                              size: 21,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        room.name,
                                        style: const TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF0F172A),
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: statusColor.withAlpha(22),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (isAlert || room.occupancyStatus == 'EMPTY') ...[
                                            Icon(
                                              isAlert ? Icons.warning_amber_rounded : Icons.schedule,
                                              size: 13,
                                              color: statusColor,
                                            ),
                                            const SizedBox(width: 4),
                                          ],
                                          Text(
                                            _getStatusBadgeText(room),
                                            style: TextStyle(
                                              color: statusColor,
                                              fontWeight: FontWeight.w600,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  '${room.acStatus ? "Ar ligado" : "Ar desligado"} • ${room.targetTemperature.toStringAsFixed(1)}°C • Ocioso total: ${formatDurationFromMinutes(room.totalWastedMinutes)}',
                                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                                ),
                                if (!isAlert && room.lastAbsenceMinutes != null && room.lastAbsenceMinutes! > 0) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'Última vez: ${formatDurationFromMinutes(room.lastAbsenceMinutes!)}',
                                    style: TextStyle(fontSize: 11.5, color: Colors.teal.shade700, fontWeight: FontWeight.w500),
                                  ),
                                ],
                                if (room.deviceId != null && room.deviceId!.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    room.deviceId!,
                                    style: TextStyle(fontSize: 11.5, color: Colors.indigo.shade400, fontWeight: FontWeight.w500),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            icon: Icon(Icons.more_vert, color: Colors.grey.shade600, size: 20),
                            color: Colors.white,
                            surfaceTintColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            onSelected: (value) async {
                              if (value == 'edit') {
                                final result = await Navigator.push<bool>(
                                  context,
                                  MaterialPageRoute(builder: (_) => RoomFormScreen(room: room)),
                                );
                                if (result == true) _refreshRooms();
                              } else if (value == 'delete') {
                                _deleteRoom(room);
                              }
                            },
                            itemBuilder: (ctx) => [
                              const PopupMenuItem(
                                value: 'edit',
                                child: Row(
                                  children: [
                                    Icon(Icons.edit_outlined, size: 18, color: Colors.indigo),
                                    SizedBox(width: 10),
                                    Text('Editar'),
                                  ],
                                ),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Row(
                                  children: [
                                    Icon(Icons.delete_outline, size: 18, color: Colors.red.shade600),
                                    const SizedBox(width: 10),
                                    Text('Excluir', style: TextStyle(color: Colors.red.shade700)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFF1E1B4B),
        foregroundColor: Colors.white,
        onPressed: () async {
          final result = await Navigator.push<bool>(
            context,
            MaterialPageRoute(builder: (_) => const RoomFormScreen()),
          );
          if (result == true) {
            _refreshRooms();
          }
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}
