import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/api_config.dart';
import '../../config/districts.dart';
import '../../services/api_service.dart';
import '../../theme/app_colors.dart';

class WorkerJobPostsScreen extends StatefulWidget {
  final bool enabled;

  const WorkerJobPostsScreen({super.key, required this.enabled});

  @override
  State<WorkerJobPostsScreen> createState() => _WorkerJobPostsScreenState();
}

class _WorkerJobPostsScreenState extends State<WorkerJobPostsScreen> {
  static const _allDistricts = '__all_districts__';

  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _searchDebounce;

  List<Map<String, dynamic>> _posts = [];
  List<Map<String, dynamic>> _trades = [];
  List<String> _workerDistricts = [];
  int? _selectedTradeId;
  String? _selectedDistrict;
  String? _selectedUrgency;
  int _page = 1;
  int _total = 0;
  int _requestSequence = 0;
  bool _loading = false;
  bool _loadingMore = false;
  bool _loadError = false;
  bool _hasMore = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    if (widget.enabled) _load();
  }

  @override
  void didUpdateWidget(covariant WorkerJobPostsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.enabled && widget.enabled) _load();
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
    if (!widget.enabled) return;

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
      _workerDistricts = _stringList(profile?['district']);
      _loading = false;
    });

    await _loadPosts();
  }

  Future<void> _loadPosts({bool loadMore = false}) async {
    if (!widget.enabled || (loadMore && (_loadingMore || !_hasMore))) return;

    final sequence = ++_requestSequence;
    if (loadMore) {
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
    if (_selectedUrgency != null) query['urgency'] = _selectedUrgency!;

    final response = await ApiService.get('/job-posts', query: query);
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

    final posts = _asMapList(response.data['data']);
    setState(() {
      _posts = loadMore ? [..._posts, ...posts] : posts;
      _page = page;
      _total = (response.data['total'] as num?)?.toInt() ?? _posts.length;
      _hasMore = response.data['next_page_url'] != null;
      _loading = false;
      _loadingMore = false;
      _loadError = false;
    });
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 260 &&
        !_loading &&
        !_loadingMore &&
        _hasMore) {
      _loadPosts(loadMore: true);
    }
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(
      const Duration(milliseconds: 400),
      () => _loadPosts(),
    );
  }

  void _selectTrade(int? id) {
    if (_selectedTradeId == id) return;
    setState(() => _selectedTradeId = id);
    _loadPosts();
  }

  void _selectUrgency(String? urgency) {
    if (_selectedUrgency == urgency) return;
    setState(() => _selectedUrgency = urgency);
    _loadPosts();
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
    _loadPosts();
  }

  Future<void> _openPostDetails(Map<String, dynamic> post) async {
    final id = post['id'];
    if (id == null) return;

    final response = await ApiService.get('/job-posts/$id');
    if (!mounted) return;
    if (!response.ok) {
      _showMessage(response.message);
      return;
    }

    final details = Map<String, dynamic>.from(response.data['job_post'] as Map);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _JobPostDetailsSheet(
        post: details,
        onApply: () {
          Navigator.of(context).pop();
          _applyForPost(details);
        },
      ),
    );
  }

  Future<void> _applyForPost(Map<String, dynamic> post) async {
    final messageController = TextEditingController();
    final message = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Postular al anuncio'),
        content: TextField(
          controller: messageController,
          maxLength: 1000,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Mensaje (opcional)',
            hintText: 'Preséntate y explica cómo puedes ayudar',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, messageController.text),
            child: const Text('Enviar postulación'),
          ),
        ],
      ),
    );
    messageController.dispose();
    if (!mounted || message == null) return;

    final response = await ApiService.post(
      '/job-posts/${post['id']}/applications',
      body: {'message': message.trim()},
    );
    if (!mounted) return;
    _showMessage(response.message);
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

  static List<String> _stringList(dynamic value) {
    if (value is List) {
      return value.map((item) => item.toString()).toList();
    }
    if (value == null || value.toString().isEmpty) return [];
    return [value.toString()];
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return const _JobsEmptyState(
        icon: Icons.person_outline,
        title: 'Completa tu perfil',
        message: 'Completa tu perfil para ver oportunidades de trabajo.',
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _buildAreaBar()),
          SliverToBoxAdapter(child: _buildSearch()),
          SliverToBoxAdapter(child: _buildTradeFilters()),
          SliverToBoxAdapter(child: _buildUrgencyFilters()),
          SliverToBoxAdapter(child: _buildListHeader()),
          if (_loading && _posts.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: CircularProgressIndicator(color: AppColors.secondary),
              ),
            )
          else if (_loadError)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _JobsEmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'No se pudieron cargar los anuncios',
                message: 'Revisa tu conexión e inténtalo nuevamente.',
                actionLabel: 'Reintentar',
                onAction: _load,
              ),
            )
          else if (_posts.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: _JobsEmptyState(
                icon: Icons.campaign_outlined,
                title: 'No hay anuncios abiertos',
                message:
                    'Cuando un cliente publique un trabajo, aparecerá aquí.',
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              sliver: SliverList.separated(
                itemCount: _posts.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) => _JobPostCard(
                  post: _posts[index],
                  onTap: () => _openPostDetails(_posts[index]),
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

  Widget _buildAreaBar() {
    final area = _workerDistricts.isEmpty
        ? 'Tacna'
        : _workerDistricts.take(2).join(', ');
    final remaining = _workerDistricts.length - 2;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          children: [
            const Icon(Icons.near_me, color: AppColors.secondary, size: 17),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                remaining > 0 ? '$area + $remaining zonas' : area,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.onSurface,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.secondary.withAlpha(20),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                '$_total abiertos',
                style: const TextStyle(
                  color: AppColors.secondary,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearch() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: TextField(
        controller: _searchController,
        onChanged: _onSearchChanged,
        onSubmitted: (_) {
          _searchDebounce?.cancel();
          _loadPosts();
        },
        textInputAction: TextInputAction.search,
        style: const TextStyle(color: AppColors.onSurface, fontSize: 13),
        decoration: InputDecoration(
          hintText: 'Buscar por problema, oficio o distrito...',
          hintStyle: const TextStyle(color: AppColors.outline, fontSize: 12),
          prefixIcon: const Icon(
            Icons.search,
            color: AppColors.outline,
            size: 19,
          ),
          suffixIcon: _searchController.text.isEmpty
              ? IconButton(
                  tooltip: 'Filtrar por distrito',
                  onPressed: _openDistrictFilter,
                  icon: const Icon(
                    Icons.tune,
                    color: AppColors.outline,
                    size: 18,
                  ),
                )
              : IconButton(
                  tooltip: 'Limpiar búsqueda',
                  onPressed: () {
                    _searchDebounce?.cancel();
                    _searchController.clear();
                    _loadPosts();
                  },
                  icon: const Icon(
                    Icons.close,
                    color: AppColors.outline,
                    size: 18,
                  ),
                ),
          filled: true,
          fillColor: AppColors.surfaceContainerLowest,
          contentPadding: const EdgeInsets.symmetric(vertical: 11),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _buildTradeFilters() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 0, 17, 6),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'ESPECIALIDAD',
                    style: TextStyle(
                      color: AppColors.onSurfaceVariant,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                InkWell(
                  onTap: _openDistrictFilter,
                  child: Text(
                    _selectedDistrict ?? 'Filtrar distrito',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _TradeFilterChip(
                  label: 'Todos',
                  selected: _selectedTradeId == null,
                  onTap: () => _selectTrade(null),
                ),
                ..._trades.map(
                  (trade) => Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: _TradeFilterChip(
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
          ),
        ],
      ),
    );
  }

  Widget _buildUrgencyFilters() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            _UrgencyChip(
              label: 'Todas',
              selected: _selectedUrgency == null,
              onTap: () => _selectUrgency(null),
            ),
            _UrgencyChip(
              label: 'Urgentes',
              icon: Icons.bolt,
              selected: _selectedUrgency == 'urgent',
              onTap: () => _selectUrgency('urgent'),
            ),
            _UrgencyChip(
              label: 'Programables',
              icon: Icons.calendar_month_outlined,
              selected: _selectedUrgency == 'scheduled',
              onTap: () => _selectUrgency('scheduled'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildListHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(17, 3, 17, 8),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Oportunidades abiertas',
              style: TextStyle(
                color: AppColors.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '$_total',
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 7),
          const Icon(
            Icons.schedule,
            size: 13,
            color: AppColors.onSurfaceVariant,
          ),
          const SizedBox(width: 3),
          const Text(
            'Más recientes',
            style: TextStyle(
              color: AppColors.onSurfaceVariant,
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _TradeFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TradeFilterChip({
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
      backgroundColor: AppColors.surfaceContainer,
      selectedColor: AppColors.primaryContainer,
      labelStyle: TextStyle(
        color: selected
            ? AppColors.onPrimaryContainer
            : AppColors.onSurfaceVariant,
        fontSize: 10,
        fontWeight: FontWeight.w700,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 7),
      side: BorderSide.none,
      shape: const StadiumBorder(),
    );
  }
}

class _UrgencyChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  const _UrgencyChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor = icon == Icons.bolt
        ? AppColors.tertiary
        : AppColors.secondary;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 3),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.surfaceContainerHigh
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 12,
                  color: selected ? activeColor : AppColors.onSurfaceVariant,
                ),
                const SizedBox(width: 3),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected
                        ? AppColors.onSurface
                        : AppColors.onSurfaceVariant,
                    fontSize: 9,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JobPostCard extends StatelessWidget {
  final Map<String, dynamic> post;
  final VoidCallback onTap;

  const _JobPostCard({required this.post, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final urgency = (post['urgency'] ?? 'scheduled').toString();
    final trade = post['trade'];
    final tradeName = trade is Map
        ? (trade['name'] ?? '').toString()
        : (post['other_trade'] ?? 'Otro oficio').toString();
    final budget = _budgetLabel(post['budget']);
    final isUrgent = urgency == 'urgent';

    return Material(
      color: AppColors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Wrap(
                      spacing: 5,
                      runSpacing: 5,
                      children: [
                        _UrgencyBadge(isUrgent: isUrgent),
                        _PostTag(label: tradeName),
                      ],
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _timeAgo(post['created_at']),
                    style: const TextStyle(
                      color: AppColors.onSurfaceVariant,
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                (post['title'] ?? '').toString(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.onSurface,
                  fontSize: 14,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 7),
              _PostClientAndDistrict(post: post),
              const SizedBox(height: 7),
              Text(
                (post['description'] ?? '').toString(),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.onSurfaceVariant,
                  fontSize: 11,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 10),
              const Divider(height: 1, color: AppColors.surfaceContainerHigh),
              const SizedBox(height: 9),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          budget == null
                              ? 'PRESUPUESTO'
                              : 'PRESUPUESTO DEL CLIENTE',
                          style: const TextStyle(
                            color: AppColors.onSurfaceVariant,
                            fontSize: 8,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          budget ?? 'A convenir según visita',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: budget == null
                                ? AppColors.onSurface
                                : AppColors.secondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            fontStyle: budget == null
                                ? FontStyle.italic
                                : FontStyle.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  TextButton.icon(
                    onPressed: onTap,
                    style: TextButton.styleFrom(
                      backgroundColor: AppColors.primaryContainer,
                      foregroundColor: AppColors.onPrimaryContainer,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_forward, size: 14),
                    label: const Text(
                      'Ver anuncio',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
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

class _UrgencyBadge extends StatelessWidget {
  final bool isUrgent;

  const _UrgencyBadge({required this.isUrgent});

  @override
  Widget build(BuildContext context) {
    final color = isUrgent ? AppColors.error : AppColors.secondary;
    final icon = isUrgent ? Icons.bolt : Icons.calendar_month_outlined;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(25),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 3),
          Text(
            isUrgent ? 'URGENTE' : 'PROGRAMABLE',
            style: TextStyle(
              color: color,
              fontSize: 8,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _PostTag extends StatelessWidget {
  final String label;

  const _PostTag({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppColors.primary,
          fontSize: 8,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _PostClientAndDistrict extends StatelessWidget {
  final Map<String, dynamic> post;

  const _PostClientAndDistrict({required this.post});

  @override
  Widget build(BuildContext context) {
    final userValue = post['user'];
    final user = userValue is Map ? userValue : <String, dynamic>{};
    final profileValue = user['client_profile'];
    final profile = profileValue is Map
        ? Map<String, dynamic>.from(profileValue)
        : <String, dynamic>{};
    final firstName = (profile['first_name'] ?? '').toString();
    final lastName = (profile['last_name'] ?? '').toString();
    final name = '$firstName $lastName'.trim();
    final displayName = name.isEmpty
        ? (user['name'] ?? 'Cliente').toString()
        : name;
    final initials = displayName
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();
    final district = (post['district'] ?? '').toString();

    return Row(
      children: [
        CircleAvatar(
          radius: 11,
          backgroundColor: AppColors.surfaceContainerHighest,
          child: Text(
            initials.isEmpty ? 'C' : initials,
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: 8,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.onSurface,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (district.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 5),
            child: Icon(Icons.circle, size: 3, color: AppColors.outline),
          ),
          const Icon(
            Icons.location_on_outlined,
            size: 12,
            color: AppColors.secondary,
          ),
          const SizedBox(width: 2),
          Expanded(
            child: Text(
              district,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.secondary,
                fontSize: 9,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _JobPostDetailsSheet extends StatelessWidget {
  final Map<String, dynamic> post;
  final VoidCallback onApply;

  const _JobPostDetailsSheet({required this.post, required this.onApply});

  @override
  Widget build(BuildContext context) {
    final trade = post['trade'];
    final tradeName = trade is Map
        ? (trade['name'] ?? '').toString()
        : (post['other_trade'] ?? 'Otro oficio').toString();
    final budget = _budgetLabel(post['budget']);
    final urgency = (post['urgency'] ?? 'scheduled').toString();
    final desiredDate = _formatDate(post['desired_date']);
    final locationLink = (post['location_link'] ?? '').toString();
    final photos = _WorkerJobPostsScreenState._asMapList(post['photos']);
    final height = MediaQuery.sizeOf(context).height * 0.88;

    return SafeArea(
      top: false,
      child: Container(
        height: height,
        decoration: const BoxDecoration(
          color: AppColors.surfaceContainerHigh,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 10, bottom: 8),
              child: SizedBox(
                width: 42,
                child: Divider(thickness: 4, color: AppColors.outlineVariant),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              _UrgencyBadge(isUrgent: urgency == 'urgent'),
                              _PostTag(label: tradeName),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Cerrar',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close, size: 19),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      (post['title'] ?? '').toString(),
                      style: const TextStyle(
                        color: AppColors.onSurface,
                        fontSize: 20,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: _PostClientAndDistrict(post: post),
                    ),
                    const SizedBox(height: 17),
                    _DetailLabel(
                      title: 'Descripción del trabajo',
                      value: (post['description'] ?? '').toString(),
                    ),
                    if (photos.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      _JobPostPhotoGallery(
                        postId: post['id'].toString(),
                        photos: photos,
                      ),
                    ],
                    if (desiredDate != null) ...[
                      const SizedBox(height: 16),
                      _DetailLabel(
                        title: 'Fecha deseada',
                        value: desiredDate,
                        icon: Icons.calendar_month_outlined,
                      ),
                    ],
                    const SizedBox(height: 16),
                    _DetailLabel(
                      title: 'Publicado',
                      value: _timeAgo(post['created_at']),
                      icon: Icons.schedule,
                    ),
                    if (locationLink.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => _openLocation(context, locationLink),
                        icon: const Icon(Icons.map_outlined, size: 18),
                        label: const Text('Ver ubicación en Google Maps'),
                      ),
                    ],
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
              decoration: const BoxDecoration(
                color: AppColors.surfaceContainer,
                border: Border(
                  top: BorderSide(color: AppColors.surfaceContainerHighest),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'PRESUPUESTO',
                          style: TextStyle(
                            color: AppColors.onSurfaceVariant,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          budget ?? 'A convenir',
                          style: TextStyle(
                            color: budget == null
                                ? AppColors.onSurface
                                : AppColors.secondary,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: onApply,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryContainer,
                      foregroundColor: AppColors.onPrimaryContainer,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    icon: const Icon(Icons.send_outlined, size: 17),
                    label: const Text(
                      'Postular',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openLocation(BuildContext context, String value) async {
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme) {
      _showError(context, 'El enlace de ubicación no es válido.');
      return;
    }

    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      _showError(context, 'No se pudo abrir la ubicación.');
    }
  }

  void _showError(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _JobPostPhotoGallery extends StatelessWidget {
  final String postId;
  final List<Map<String, dynamic>> photos;

  const _JobPostPhotoGallery({required this.postId, required this.photos});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'FOTOS DEL PROBLEMA (${photos.length})',
          style: const TextStyle(
            color: AppColors.onSurfaceVariant,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 9),
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: photos.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) => _JobPostPhoto(
              url:
                  '${ApiConfig.baseUrl}/job-posts/$postId/photos/${photos[index]['id']}',
            ),
          ),
        ),
      ],
    );
  }
}

class _JobPostPhoto extends StatefulWidget {
  final String url;

  const _JobPostPhoto({required this.url});

  @override
  State<_JobPostPhoto> createState() => _JobPostPhotoState();
}

class _JobPostPhotoState extends State<_JobPostPhoto> {
  late final Future<String?> _token = ApiService.getToken();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _token,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            width: 140,
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        if (snapshot.data == null) {
          return const SizedBox(
            width: 140,
            child: Center(
              child: Icon(
                Icons.broken_image_outlined,
                color: AppColors.outline,
                size: 32,
              ),
            ),
          );
        }

        final headers = {'Authorization': 'Bearer ${snapshot.data}'};
        return GestureDetector(
          onTap: () => showDialog<void>(
            context: context,
            builder: (context) => Dialog(
              backgroundColor: AppColors.surfaceContainerHigh,
              child: InteractiveViewer(
                child: Image.network(
                  widget.url,
                  headers: headers,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.broken_image_outlined,
                    color: AppColors.outline,
                    size: 56,
                  ),
                ),
              ),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 140,
              child: Image.network(
                widget.url,
                headers: headers,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: AppColors.surfaceContainer,
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.broken_image_outlined,
                    color: AppColors.outline,
                    size: 32,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DetailLabel extends StatelessWidget {
  final String title;
  final String value;
  final IconData? icon;

  const _DetailLabel({required this.title, required this.value, this.icon});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: AppColors.secondary),
              const SizedBox(width: 5),
            ],
            Text(
              title.toUpperCase(),
              style: const TextStyle(
                color: AppColors.onSurfaceVariant,
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.onSurface,
            fontSize: 13,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

class _JobsEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _JobsEmptyState({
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

String? _budgetLabel(dynamic value) {
  final amount = double.tryParse(value?.toString() ?? '');
  if (amount == null) return null;
  final formatted = amount == amount.roundToDouble()
      ? amount.toStringAsFixed(0)
      : amount.toStringAsFixed(2);
  return 'S/ $formatted';
}

String _timeAgo(dynamic value) {
  final published = DateTime.tryParse(value?.toString() ?? '');
  if (published == null) return '';

  final difference = DateTime.now().toUtc().difference(published.toUtc());
  if (difference.isNegative || difference.inMinutes < 1) {
    return 'Hace un momento';
  }
  if (difference.inMinutes < 60) return 'Hace ${difference.inMinutes} min';
  if (difference.inHours < 24) return 'Hace ${difference.inHours} h';
  if (difference.inHours < 48) return 'Ayer';
  return 'Hace ${difference.inDays} días';
}

String? _formatDate(dynamic value) {
  if (value == null) return null;
  final date = DateTime.tryParse(value.toString());
  if (date == null) return null;
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day/$month/${date.year}';
}
