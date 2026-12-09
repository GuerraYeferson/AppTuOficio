import 'dart:async';

import 'package:flutter/material.dart';

import '../../config/districts.dart';
import '../../services/api_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/worker_reviews.dart';
import 'client_worker_profile_screen.dart';

class ClientWorkersScreen extends StatefulWidget {
  final VoidCallback onOpenProfile;
  final bool profileCompleted;

  const ClientWorkersScreen({
    super.key,
    required this.onOpenProfile,
    required this.profileCompleted,
  });

  @override
  State<ClientWorkersScreen> createState() => _ClientWorkersScreenState();
}

class _ClientWorkersScreenState extends State<ClientWorkersScreen> {
  static const _allDistricts = '__all_districts__';

  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _searchDebounce;

  List<Map<String, dynamic>> _workers = [];
  List<Map<String, dynamic>> _trades = [];
  String? _selectedDistrict;
  int? _selectedTradeId;
  int _page = 1;
  int _total = 0;
  int _requestSequence = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _loadError = false;
  bool _profileMissing = false;
  bool _hasMore = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load();
  }

  @override
  void didUpdateWidget(covariant ClientWorkersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.profileCompleted && widget.profileCompleted) {
      _load();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = false;
    });

    final results = await Future.wait([
      ApiService.get('/trades'),
      ApiService.get('/profile'),
    ]);
    final tradesResponse = results[0];
    final profileResponse = results[1];

    if (!mounted) return;

    if (!tradesResponse.ok ||
        (!profileResponse.ok && profileResponse.statusCode != 404)) {
      setState(() {
        _loading = false;
        _loadError = true;
      });
      return;
    }

    final profile = profileResponse.ok
        ? Map<String, dynamic>.from(profileResponse.data['profile'] as Map)
        : null;

    setState(() {
      _trades = _asMapList(tradesResponse.data['trades']);
      _profileMissing = profile == null;
      _loading = false;
    });

    if (profile != null) {
      await _loadWorkers();
    }
  }

  Future<void> _loadWorkers({bool loadMore = false}) async {
    if (_profileMissing || _loadingMore) return;

    final sequence = ++_requestSequence;
    if (loadMore) {
      if (!_hasMore) return;
      setState(() => _loadingMore = true);
    } else {
      setState(() {
        _loading = true;
        _loadingMore = false;
        _loadError = false;
      });
    }

    final page = loadMore ? _page + 1 : 1;
    final query = <String, String>{'page': '$page'};
    final search = _searchController.text.trim();
    if (search.isNotEmpty) query['search'] = search;
    if (_selectedTradeId != null) {
      query['trade_id'] = '$_selectedTradeId';
    }
    if (_selectedDistrict != null) query['district'] = _selectedDistrict!;

    final response = await ApiService.get('/workers', query: query);
    if (!mounted || sequence != _requestSequence) return;

    if (!response.ok) {
      setState(() {
        _loading = false;
        _loadingMore = false;
        _loadError = !loadMore;
      });
      if (loadMore) _showMessage(response.message);
      return;
    }

    final workers = _asMapList(response.data['data']);
    setState(() {
      _workers = loadMore ? [..._workers, ...workers] : workers;
      _page = page;
      _total = (response.data['total'] as num?)?.toInt() ?? _workers.length;
      _hasMore = response.data['next_page_url'] != null;
      _loading = false;
      _loadingMore = false;
      _loadError = false;
    });
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 240 &&
        !_loading &&
        !_loadingMore &&
        _hasMore) {
      _loadWorkers(loadMore: true);
    }
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(
      const Duration(milliseconds: 400),
      () => _loadWorkers(),
    );
  }

  void _selectTrade(int? id) {
    if (_selectedTradeId == id) return;
    setState(() => _selectedTradeId = id);
    _loadWorkers();
  }

  Future<void> _openDistrictFilter() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surfaceContainerHigh,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Text(
                'Filtrar por distrito',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ListTile(
              leading: Icon(
                _selectedDistrict == null
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: AppColors.secondary,
              ),
              title: const Text('Todos los distritos'),
              onTap: () => Navigator.pop(context, _allDistricts),
            ),
            ...Districts.list.map(
              (district) => ListTile(
                leading: Icon(
                  _selectedDistrict == district
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: AppColors.secondary,
                ),
                title: Text(district),
                onTap: () => Navigator.pop(context, district),
              ),
            ),
          ],
        ),
      ),
    );

    if (!mounted || selected == null) return;
    setState(() {
      _selectedDistrict = selected == _allDistricts ? null : selected;
    });
    _loadWorkers();
  }

  Future<void> _openWorkerDetails(Map<String, dynamic> worker) async {
    final id = worker['id'];
    if (id == null) return;

    final response = await ApiService.get('/workers/$id');
    if (!mounted) return;
    if (!response.ok) {
      _showMessage(response.message);
      return;
    }

    final details = Map<String, dynamic>.from(response.data['worker'] as Map);
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ClientWorkerProfileScreen(
          worker: details,
          onContact: () => _contactWorker(details),
        ),
      ),
    );
  }

  Future<void> _contactWorker(Map<String, dynamic> worker) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Contactar trabajador'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.chat_outlined),
              title: const Text('Contactar sin anuncio'),
              subtitle: const Text('Inicia una conversación privada.'),
              onTap: () => Navigator.pop(context, 'contact'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.work_outline),
              title: const Text('Invitar para un anuncio'),
              subtitle: const Text('Elige uno de tus anuncios abiertos.'),
              onTap: () => Navigator.pop(context, 'invitation'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;

    if (choice == 'contact') {
      await _sendDirectContact(worker);
    } else {
      await _inviteForPost(worker);
    }
  }

  Future<void> _sendDirectContact(Map<String, dynamic> worker) async {
    final name = '${worker['first_name'] ?? ''} ${worker['last_name'] ?? ''}'
        .trim();
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => _DirectContactDialog(
        workerName: name.isEmpty ? 'este trabajador' : name,
        onSubmit: (message) => ApiService.post(
          '/workers/${worker['id']}/contacts',
          body: {'message': message},
        ),
      ),
    );
    if (!mounted || sent != true) return;
    _showMessage(
      'Solicitud enviada. Podrás conversar cuando el trabajador acepte.',
    );
  }

  Future<void> _inviteForPost(Map<String, dynamic> worker) async {
    final postsResponse = await ApiService.get(
      '/job-posts',
      query: {'status': 'open', 'per_page': '100'},
    );
    if (!mounted) return;
    if (!postsResponse.ok) {
      _showMessage(postsResponse.message);
      return;
    }

    final data = postsResponse.data['data'];
    final posts = data is List
        ? data
              .whereType<Map>()
              .map(Map<String, dynamic>.from)
              .where((post) => post['status'] == 'open')
              .toList()
        : <Map<String, dynamic>>[];
    if (posts.isEmpty) {
      _showMessage('Publica un anuncio abierto antes de invitar.');
      return;
    }

    final result = await showDialog<bool>(
      context: context,
      builder: (_) => _InviteWorkerDialog(
        posts: posts,
        onSubmit: (postId, message) => ApiService.post(
          '/workers/${worker['id']}/invitations',
          body: {'job_post_id': postId, 'message': message},
        ),
      ),
    );
    if (!mounted) return;
    if (result == true) {
      _showMessage('La invitación fue enviada.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  static List<Map<String, dynamic>> _asMapList(dynamic value) {
    if (value is! List) return [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _buildSearchBar()),
          SliverToBoxAdapter(child: _buildTradeFilters()),
          SliverToBoxAdapter(child: _buildResultsHeader()),
          if (_profileMissing)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyState(
                icon: Icons.person_outline,
                title: 'Completa tu perfil',
                message: 'Necesitamos tu distrito para mostrarte trabajadores disponibles cerca de ti.',
                actionLabel: 'Ir a Mi perfil',
                onAction: widget.onOpenProfile,
              ),
            )
          else if (_loading && _workers.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: CircularProgressIndicator(color: AppColors.secondary),
              ),
            )
          else if (_loadError)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'No se pudo cargar la lista',
                message: 'Revisa tu conexión e inténtalo nuevamente.',
                actionLabel: 'Reintentar',
                onAction: _load,
              ),
            )
          else if (_workers.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyState(
                icon: Icons.engineering_outlined,
                title: 'No encontramos trabajadores',
                message:
                    'Prueba con otro oficio, distrito o término de búsqueda.',
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              sliver: SliverList.separated(
                itemCount: _workers.length,
                separatorBuilder: (_, _) => const SizedBox(height: 14),
                itemBuilder: (context, index) => _WorkerCard(
                  worker: _workers[index],
                  onTap: () => _openWorkerDetails(_workers[index]),
                  onContactTap: () => _contactWorker(_workers[index]),
                ),
              ),
            ),
          if (_loadingMore)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.only(bottom: 24),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.secondary),
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              onSubmitted: (_) {
                _searchDebounce?.cancel();
                _loadWorkers();
              },
              textInputAction: TextInputAction.search,
              style: const TextStyle(color: AppColors.onSurface),
              decoration: InputDecoration(
                hintText: 'Buscar por nombre, oficio o distrito...',
                hintStyle: const TextStyle(
                  color: AppColors.outline,
                  fontSize: 13,
                ),
                prefixIcon: const Icon(
                  Icons.search,
                  color: AppColors.outline,
                  size: 20,
                ),
                filled: true,
                fillColor: AppColors.surfaceContainerLow,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _searchDebounce?.cancel();
                          _searchController.clear();
                          _loadWorkers();
                        },
                        icon: const Icon(
                          Icons.close,
                          size: 18,
                          color: AppColors.outline,
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: AppColors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: _openDistrictFilter,
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 48,
                height: 48,
                child: Icon(
                  Icons.tune,
                  color: _selectedDistrict == null
                      ? AppColors.secondary
                      : AppColors.primary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTradeFilters() {
    return SizedBox(
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _TradeChip(
            label: 'Todos',
            selected: _selectedTradeId == null,
            onTap: () => _selectTrade(null),
          ),
          ..._trades.map(
            (trade) => Padding(
              padding: const EdgeInsets.only(left: 8),
              child: _TradeChip(
                label: (trade['name'] ?? '').toString(),
                selected: _selectedTradeId == trade['id'],
                onTap: () {
                  final id = (trade['id'] as num?)?.toInt();
                  if (id != null) _selectTrade(id);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsHeader() {
    final countText = _selectedDistrict == null
        ? '$_total disponibles'
        : '$_total disponibles en tu zona';

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'TRABAJADORES DISPONIBLES',
              style: TextStyle(
                color: AppColors.outline,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const Icon(Icons.circle, size: 7, color: AppColors.secondary),
          const SizedBox(width: 5),
          Text(
            countText,
            style: const TextStyle(
              color: AppColors.secondary,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _TradeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TradeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      backgroundColor: AppColors.surfaceContainerHigh,
      selectedColor: AppColors.primaryContainer,
      labelStyle: TextStyle(
        color: selected ? AppColors.onPrimaryContainer : AppColors.onSurface,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      side: BorderSide.none,
      shape: const StadiumBorder(),
    );
  }
}

class _WorkerCard extends StatelessWidget {
  final Map<String, dynamic> worker;
  final VoidCallback onTap;
  final VoidCallback onContactTap;

  const _WorkerCard({
    required this.worker,
    required this.onTap,
    required this.onContactTap,
  });

  List<Map<String, dynamic>> get _trades {
    final value = worker['trades'];
    if (value is! List) return [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  List<String> get _districts {
    final value = worker['district'];
    if (value is List) return value.map((item) => item.toString()).toList();
    if (value == null || value.toString().isEmpty) return [];
    return [value.toString()];
  }

  List<String> get _otherTrades => (worker['other_trades'] ?? '')
      .toString()
      .split(',')
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .toList();

  String get _fullName =>
      '${worker['first_name'] ?? ''} ${worker['last_name'] ?? ''}'.trim();

  String get _initials {
    final parts = _fullName
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty);
    return parts.take(2).map((part) => part[0].toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    final trades = _trades;
    final extraTrades = _otherTrades;
    final years = (worker['years_experience'] as num?)?.toInt() ?? 0;
    final available = worker['is_available'] == true;
    final districtLabel = _districts.join(', ');
    final firstTrade = trades.isNotEmpty
        ? (trades.first['name'] ?? '').toString()
        : (extraTrades.isNotEmpty ? extraTrades.first : 'Oficios varios');
    final secondaryTrades = [
      ...trades.skip(1).map((trade) => (trade['name'] ?? '').toString()),
      ...extraTrades.skip(trades.isEmpty ? 1 : 0),
    ];

    return Material(
      color: AppColors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 25,
                    backgroundColor: AppColors.surfaceContainerHigh,
                    child: Text(
                      _initials.isEmpty ? '?' : _initials,
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _fullName.isEmpty ? 'Trabajador' : _fullName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.onSurface,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          years == 1
                              ? '1 año de experiencia'
                              : '$years años de experiencia',
                          style: const TextStyle(
                            color: AppColors.secondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        WorkerRatingStars(
                          average: double.tryParse(
                            worker['reviews_avg_rating']?.toString() ?? '',
                          ),
                          count:
                              (worker['reviews_count'] as num?)?.toInt() ?? 0,
                          size: 12,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _AvailabilityBadge(available: available),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _InfoChip(label: firstTrade, primary: true),
                  ...secondaryTrades
                      .take(3)
                      .map((trade) => _InfoChip(label: trade)),
                ],
              ),
              if ((worker['description'] ?? '')
                  .toString()
                  .trim()
                  .isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  worker['description'].toString(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.onSurfaceVariant,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              const Divider(height: 1, color: AppColors.surfaceContainerHigh),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 17,
                    color: AppColors.outline,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      districtLabel.isEmpty
                          ? 'Zona no especificada'
                          : districtLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: onContactTap,
                    style: TextButton.styleFrom(
                      backgroundColor: AppColors.primaryContainer,
                      foregroundColor: AppColors.onPrimaryContainer,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    icon: const Icon(Icons.chat_outlined, size: 17),
                    label: const Text(
                      'Contactar',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DirectContactDialog extends StatefulWidget {
  final String workerName;
  final Future<ApiResponse> Function(String message) onSubmit;

  const _DirectContactDialog({
    required this.workerName,
    required this.onSubmit,
  });

  @override
  State<_DirectContactDialog> createState() => _DirectContactDialogState();
}

class _DirectContactDialogState extends State<_DirectContactDialog> {
  final _formKey = GlobalKey<FormState>();
  final _messageController = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _sending = true);
    final response = await widget.onSubmit(_messageController.text.trim());
    if (!mounted) return;

    if (response.ok) {
      Navigator.of(context).pop(true);
      return;
    }

    setState(() => _sending = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(response.message)));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Iniciar contacto'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cuéntale a ${widget.workerName} qué servicio necesitas.'),
            const SizedBox(height: 12),
            TextFormField(
              controller: _messageController,
              enabled: !_sending,
              autofocus: true,
              minLines: 3,
              maxLines: 5,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'Descripción breve',
                hintText: 'Describe el trabajo que necesitas realizar',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final message = value?.trim() ?? '';
                if (message.length < 10) {
                  return 'Describe el servicio con al menos 10 caracteres.';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _sending ? null : _submit,
          child: _sending
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Enviar solicitud'),
        ),
      ],
    );
  }
}

class _InviteWorkerDialog extends StatefulWidget {
  final List<Map<String, dynamic>> posts;
  final Future<ApiResponse> Function(int postId, String message) onSubmit;

  const _InviteWorkerDialog({required this.posts, required this.onSubmit});

  @override
  State<_InviteWorkerDialog> createState() => _InviteWorkerDialogState();
}

class _InviteWorkerDialogState extends State<_InviteWorkerDialog> {
  final _messageController = TextEditingController();
  late int _selectedPostId = (widget.posts.first['id'] as num).toInt();
  bool _sending = false;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _sending = true);
    final response = await widget.onSubmit(
      _selectedPostId,
      _messageController.text.trim(),
    );
    if (!mounted) return;

    if (response.ok) {
      Navigator.of(context).pop(true);
      return;
    }

    setState(() => _sending = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(response.message)));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Invitar trabajador'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<int>(
            initialValue: _selectedPostId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Anuncio abierto'),
            items: widget.posts
                .map(
                  (post) => DropdownMenuItem(
                    value: (post['id'] as num).toInt(),
                    child: Text(
                      (post['title'] ?? 'Anuncio').toString(),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: _sending
                ? null
                : (value) {
                    if (value != null) {
                      setState(() => _selectedPostId = value);
                    }
                  },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _messageController,
            maxLength: 1000,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Mensaje (opcional)',
              hintText: 'Cuéntale brevemente sobre el trabajo',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _sending ? null : _submit,
          child: _sending
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Enviar invitación'),
        ),
      ],
    );
  }
}

class _AvailabilityBadge extends StatelessWidget {
  final bool available;

  const _AvailabilityBadge({required this.available});

  @override
  Widget build(BuildContext context) {
    final color = available ? const Color(0xFF34D399) : AppColors.outline;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 7, color: color),
          const SizedBox(width: 5),
          Text(
            available ? 'Disponible' : 'No disponible',
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final String label;
  final bool primary;

  const _InfoChip({required this.label, this.primary = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: primary
            ? AppColors.primaryContainer.withAlpha(50)
            : AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: primary ? AppColors.primary : AppColors.onSurfaceVariant,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: AppColors.outline),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.onSurface,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.onSurfaceVariant,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 18),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
