import 'package:flutter/material.dart';
import '../models/room_model.dart';
import '../services/api_config.dart';
import '../services/auth_service.dart';
import '../services/room_service.dart';
import '../utils/duration_formatter.dart';
import '../widgets/ble_wifi_config_modal.dart';
import 'login_screen.dart';
import 'room_form_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final RoomService _roomService = RoomService();
  List<RoomModel> _rooms = [];
  bool _isLoadingRooms = true;
  bool _isTestingPing = false;
  int? _latencyMs;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoadingRooms = true);
    try {
      final rooms = await _roomService.getRooms();
      final ping = await _roomService.pingBackend();
      if (!mounted) return;
      setState(() {
        _rooms = rooms;
        _latencyMs = ping;
        _isLoadingRooms = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingRooms = false);
    }
  }

  String _formatLastSeen(DateTime? updatedAt) {
    if (updatedAt == null) return 'Sem sinal';
    final diff = DateTime.now().difference(updatedAt);
    if (diff.inSeconds < 10) return 'Agora';
    if (diff.inSeconds < 60) return 'Há ${diff.inSeconds} s';
    if (diff.inMinutes < 60) return 'Há ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'Há ${diff.inHours} h';
    return 'Há ${diff.inDays} d';
  }

  void _confirmLogout() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Sair da conta'),
        content: const Text('Deseja desconectar do Energy Guard?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700, foregroundColor: Colors.white),
            onPressed: () {
              AuthService.logout();
              Navigator.pop(ctx);
              Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
            },
            child: const Text('Sair'),
          ),
        ],
      ),
    );
  }

  void _showServerConfigDialog() {
    final hostController = TextEditingController(text: ApiConfig.host);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Servidor API', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        content: TextField(
          controller: hostController,
          decoration: InputDecoration(
            labelText: 'Host / IP',
            hintText: 'ex: 192.168.1.15',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            prefixIcon: const Icon(Icons.dns_outlined),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E1B4B), foregroundColor: Colors.white),
            onPressed: () async {
              ApiConfig.updateHost(hostController.text);
              Navigator.pop(ctx);
              await _testPing();
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
  }

  Future<void> _testPing() async {
    setState(() => _isTestingPing = true);
    final latency = await _roomService.pingBackend();
    final rooms = await _roomService.getRooms();
    if (!mounted) return;
    setState(() {
      _latencyMs = latency;
      _rooms = rooms;
      _isTestingPing = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(latency != null ? 'Conectado (${latency}ms)' : 'Servidor offline'),
        backgroundColor: latency != null ? Colors.teal.shade700 : Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _handleEditRoom(RoomModel room) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => RoomFormScreen(room: room)),
    );
    if (result == true) _loadData();
  }

  Future<void> _handleResetSingleRoomMetrics(RoomModel room) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Zerar contador'),
        content: Text('Zerar o tempo ocioso de "${room.name}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E1B4B), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Zerar'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    try {
      await _roomService.resetRoomMetrics(room.id, adminPassword: AuthService.adminPassword);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Contador de "${room.name}" zerado'), backgroundColor: Colors.teal.shade700, behavior: SnackBarBehavior.floating),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e'), backgroundColor: Colors.red.shade700));
    }
  }

  Future<void> _handleDeleteRoom(RoomModel room) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Excluir sala'),
        content: Text('Deseja excluir "${room.name}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    try {
      await _roomService.deleteRoom(room.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: const Text('Sala excluída'), backgroundColor: Colors.teal.shade700, behavior: SnackBarBehavior.floating),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e'), backgroundColor: Colors.red.shade700));
    }
  }

  Future<void> _handleUnlinkDevice(RoomModel room) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Desvincular dispositivo'),
        content: Text('Remover "${room.deviceId}" da sala "${room.name}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange.shade800, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Desvincular'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    try {
      await _roomService.unlinkDevice(room.id, adminPassword: AuthService.adminPassword);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: const Text('Dispositivo desvinculado'), backgroundColor: Colors.teal.shade700, behavior: SnackBarBehavior.floating),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e'), backgroundColor: Colors.red.shade700));
    }
  }

  Future<void> _handleLinkOrReconfigureBle(RoomModel room) async {
    final newDeviceId = await BleWifiConfigModal.show(context);
    if (newDeviceId == null || newDeviceId.isEmpty || !mounted) return;

    try {
      await _roomService.updateRoom(room.id, {
        'name': room.name,
        'deviceId': newDeviceId,
        'targetTemperature': room.targetTemperature,
        'portabilityPassword': AuthService.adminPassword,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Dispositivo "$newDeviceId" vinculado'), backgroundColor: Colors.teal.shade700, behavior: SnackBarBehavior.floating),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e'), backgroundColor: Colors.red.shade700));
    }
  }

  Future<void> _handleResetAllMetrics() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Zerar todos os contadores'),
        content: const Text('Isso zerará o tempo ocioso de todas as salas.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E1B4B), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Zerar tudo'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    try {
      await _roomService.resetAllMetrics(adminPassword: AuthService.adminPassword);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: const Text('Contadores zerados'), backgroundColor: Colors.teal.shade700, behavior: SnackBarBehavior.floating),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e'), backgroundColor: Colors.red.shade700));
    }
  }

  void _showBatchTemperatureDialog() {
    final tempController = TextEditingController(text: '23.0');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Temperatura padrão', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        content: TextField(
          controller: tempController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Temperatura (°C)',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            prefixIcon: const Icon(Icons.thermostat_outlined),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1E1B4B), foregroundColor: Colors.white),
            onPressed: () async {
              final temp = double.tryParse(tempController.text.trim());
              if (temp == null || temp < 10 || temp > 40) return;
              Navigator.pop(ctx);
              try {
                await _roomService.updateBatchTemperature(temp, adminPassword: AuthService.adminPassword);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Temperatura padronizada em ${temp.toStringAsFixed(1)}°C'), backgroundColor: Colors.teal.shade700, behavior: SnackBarBehavior.floating),
                );
                _loadData();
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erro: $e'), backgroundColor: Colors.red.shade700));
              }
            },
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userEmail = AuthService.currentUserEmail ?? 'admin@energyguard.com';
    final totalWasted = _rooms.fold<double>(0.0, (sum, r) => sum + r.totalWastedMinutes);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Perfil', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
        backgroundColor: const Color(0xFF1E1B4B),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData, tooltip: 'Atualizar'),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: RefreshIndicator(
            onRefresh: _loadData,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              children: [
                // CONTA
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        radius: 24,
                        backgroundColor: Color(0xFFEEF2FF),
                        child: Icon(Icons.person, size: 26, color: Color(0xFF1E1B4B)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AuthService.displayName,
                              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                            ),
                            Text(userEmail, style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600)),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: _confirmLogout,
                        style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
                        child: const Text('Sair', style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),
                _buildSectionHeader('AÇÕES GERAIS'),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.restart_alt, color: Color(0xFF1E1B4B)),
                        title: const Text('Zerar contadores de ociosidade', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                        subtitle: Text('Total acumulado: ${formatDurationFromMinutes(totalWasted)}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                        trailing: const Icon(Icons.chevron_right, size: 20),
                        onTap: _handleResetAllMetrics,
                      ),
                      Divider(height: 1, color: Colors.grey.shade200),
                      ListTile(
                        leading: const Icon(Icons.thermostat_outlined, color: Color(0xFF1E1B4B)),
                        title: const Text('Padronizar temperatura', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                        subtitle: Text('Aplicar referência em todas as salas', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                        trailing: const Icon(Icons.chevron_right, size: 20),
                        onTap: _showBatchTemperatureDialog,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),
                _buildSectionHeader('SERVIDOR'),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: ListTile(
                    leading: Icon(
                      Icons.circle,
                      size: 12,
                      color: _latencyMs != null ? Colors.teal : Colors.red.shade400,
                    ),
                    title: Text(
                      '${ApiConfig.host}:${ApiConfig.backendPort}',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                    ),
                    subtitle: Text(
                      _latencyMs != null ? 'Online (${_latencyMs}ms)' : 'Offline',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: _isTestingPing
                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.network_check, size: 20, color: Color(0xFF1E1B4B)),
                          onPressed: _isTestingPing ? null : _testPing,
                          tooltip: 'Testar conexão',
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 20, color: Color(0xFF1E1B4B)),
                          onPressed: _showServerConfigDialog,
                          tooltip: 'Alterar IP',
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 20),
                _buildSectionHeader('DISPOSITIVOS E SALAS'),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: _isLoadingRooms
                      ? const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      : _rooms.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(20),
                              child: Text('Nenhuma sala cadastrada', style: TextStyle(color: Colors.grey.shade600)),
                            )
                          : Column(
                              children: [
                                for (int i = 0; i < _rooms.length; i++) ...[
                                  _buildRoomTile(_rooms[i]),
                                  if (i < _rooms.length - 1) Divider(height: 1, color: Colors.grey.shade200),
                                ],
                              ],
                            ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: Colors.grey.shade600,
        ),
      ),
    );
  }

  Widget _buildRoomTile(RoomModel room) {
    final hasDevice = room.deviceId != null && room.deviceId!.isNotEmpty;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Icon(
        hasDevice ? Icons.developer_board : Icons.link_off,
        color: hasDevice ? Colors.teal.shade700 : Colors.orange.shade800,
        size: 22,
      ),
      title: Text(
        room.name,
        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
      ),
      subtitle: Text(
        hasDevice
            ? '${room.deviceId} • Último sinal: ${_formatLastSeen(room.updatedAt)}'
            : 'Sem dispositivo vinculado',
        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
      ),
      trailing: PopupMenuButton<String>(
        icon: Icon(Icons.more_vert, color: Colors.grey.shade600, size: 20),
        color: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onSelected: (value) {
          if (value == 'edit') _handleEditRoom(room);
          if (value == 'reset') _handleResetSingleRoomMetrics(room);
          if (value == 'ble') _handleLinkOrReconfigureBle(room);
          if (value == 'unlink') _handleUnlinkDevice(room);
          if (value == 'delete') _handleDeleteRoom(room);
        },
        itemBuilder: (ctx) => [
          const PopupMenuItem(
            value: 'edit',
            child: Row(children: [Icon(Icons.edit_outlined, size: 18, color: Colors.indigo), SizedBox(width: 10), Text('Editar sala')]),
          ),
          PopupMenuItem(
            value: 'reset',
            child: Row(children: [Icon(Icons.restart_alt, size: 18, color: Colors.teal.shade700), const SizedBox(width: 10), const Text('Zerar tempo')]),
          ),
          PopupMenuItem(
            value: 'ble',
            child: Row(
              children: [
                const Icon(Icons.bluetooth, size: 18, color: Color(0xFF1E1B4B)),
                const SizedBox(width: 10),
                Text(hasDevice ? 'Configurar Wi-Fi (BLE)' : 'Vincular dispositivo'),
              ],
            ),
          ),
          if (hasDevice)
            PopupMenuItem(
              value: 'unlink',
              child: Row(
                children: [
                  Icon(Icons.link_off, size: 18, color: Colors.orange.shade800),
                  const SizedBox(width: 10),
                  Text('Desvincular', style: TextStyle(color: Colors.orange.shade900)),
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
    );
  }
}
