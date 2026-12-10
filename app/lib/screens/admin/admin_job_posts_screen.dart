import 'package:flutter/material.dart';

import '../../config/api_config.dart';
import '../../services/api_service.dart';
import '../../theme/app_colors.dart';

TextStyle _adminPostText(
  BuildContext context, {
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = AppColors.onSurface,
}) {
  return Theme.of(context).textTheme.bodyMedium!
      .copyWith(fontSize: size, fontWeight: weight, color: color);
}

List<Map<String, dynamic>> _adminPostList(dynamic value) {
  return ((value as List?) ?? [])
      .map((item) => Map<String, dynamic>.from(item as Map))
      .toList();
}

class AdminJobPostsScreen extends StatefulWidget {
  const AdminJobPostsScreen({super.key});

  @override
  State<AdminJobPostsScreen> createState() => _AdminJobPostsScreenState();
}

class _AdminJobPostsScreenState extends State<AdminJobPostsScreen> {
  List<Map<String, dynamic>> _posts = [];
  String? _blockedFilter;
  String? _token;
  bool _loading = true;
  bool _loadError = false;
  bool _loadingMore = false;
  bool _hasMore = false;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _notice(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _loadError = false;
      });
    }

    final query = <String, String>{'page': '1'};
    if (_blockedFilter != null) query['blocked'] = _blockedFilter!;

    final response = await ApiService.get('/admin/job-posts', query: query);
    final token = await ApiService.getToken();
    if (!mounted) return;

    if (!response.ok) {
      if (silent) {
        _notice('No se pudieron actualizar los anuncios.');
      } else {
        setState(() {
          _loading = false;
          _loadError = true;
        });
      }
      return;
    }

    setState(() {
      _posts = _adminPostList(response.data['data']);
      _token = token;
      _page = 1;
      _hasMore = response.data['next_page_url'] != null;
      _loading = false;
      _loadError = false;
    });
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);

    final query = <String, String>{'page': '${_page + 1}'};
    if (_blockedFilter != null) query['blocked'] = _blockedFilter!;
    final response = await ApiService.get('/admin/job-posts', query: query);
    if (!mounted) return;

    if (!response.ok) {
      setState(() => _loadingMore = false);
      _notice('No se pudieron cargar más anuncios.');
      return;
    }

    setState(() {
      _posts.addAll(_adminPostList(response.data['data']));
      _page++;
      _hasMore = response.data['next_page_url'] != null;
      _loadingMore = false;
    });
  }

  Future<void> _moderate(Map<String, dynamic> post) async {
    final isBlocked = post['is_blocked'] == true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          isBlocked ? Icons.visibility_outlined : Icons.block_outlined,
          color: isBlocked ? AppColors.secondary : AppColors.error,
        ),
        title: Text(isBlocked ? 'Desbloquear anuncio' : 'Bloquear anuncio'),
        content: Text(
          isBlocked
              ? 'El anuncio volverá a estar visible de acuerdo con su estado actual.'
              : 'El anuncio dejará de aparecer a los trabajadores y no podrá recibir nuevas postulaciones. El cliente conservará el anuncio en su perfil.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: isBlocked
                ? null
                : FilledButton.styleFrom(
                    backgroundColor: AppColors.error,
                    foregroundColor: Colors.white,
                  ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(isBlocked ? 'Desbloquear' : 'Bloquear'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    final id = post['id'];
    final action = isBlocked ? 'unblock' : 'block';
    final response = await ApiService.post('/admin/job-posts/$id/$action');
    if (!mounted) return;

    if (!response.ok) {
      _notice(response.message);
      return;
    }

    _notice(response.message);
    await _load(silent: true);
  }

  void _showDetails(Map<String, dynamic> post) {
    showDialog<void>(
      context: context,
      builder: (context) => _AdminPostDetailsDialog(post: post, token: _token),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off, size: 48, color: AppColors.outline),
              const SizedBox(height: 12),
              Text(
                'No se pudieron cargar los anuncios',
                style: _adminPostText(context, size: 16),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('Reintentar')),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Text(
            'Anuncios publicados',
            style: _adminPostText(context, size: 22, weight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'Revisa las publicaciones y bloquea las que incumplan las normas.',
            style: _adminPostText(
              context,
              size: 12,
              color: AppColors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _AdminPostFilter(
                  label: 'Todos',
                  selected: _blockedFilter == null,
                  onTap: () => _setFilter(null),
                ),
                const SizedBox(width: 8),
                _AdminPostFilter(
                  label: 'Sin bloquear',
                  selected: _blockedFilter == 'false',
                  onTap: () => _setFilter('false'),
                ),
                const SizedBox(width: 8),
                _AdminPostFilter(
                  label: 'Bloqueados',
                  selected: _blockedFilter == 'true',
                  onTap: () => _setFilter('true'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'PUBLICACIONES RECIENTES',
                style: _adminPostText(
                  context,
                  size: 10,
                  weight: FontWeight.w700,
                  color: AppColors.outline,
                ),
              ),
              Text(
                'Las más nuevas primero',
                style: _adminPostText(
                  context,
                  size: 11,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_posts.isEmpty)
            _buildEmpty()
          else
            ..._posts.map(
              (post) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _AdminPostCard(
                  post: post,
                  token: _token,
                  onDetails: () => _showDetails(post),
                  onModerate: () => _moderate(post),
                ),
              ),
            ),
          if (_hasMore)
            Center(
              child: _loadingMore
                  ? const Padding(
                      padding: EdgeInsets.all(8),
                      child: CircularProgressIndicator(),
                    )
                  : TextButton(
                      onPressed: _loadMore,
                      child: const Text('Cargar más'),
                    ),
            ),
        ],
      ),
    );
  }

  void _setFilter(String? value) {
    if (_blockedFilter == value) return;
    setState(() => _blockedFilter = value);
    _load();
  }

  Widget _buildEmpty() {
    final message = _blockedFilter == 'true'
        ? 'No hay anuncios bloqueados.'
        : _blockedFilter == 'false'
        ? 'No hay anuncios sin bloquear.'
        : 'Aún no hay anuncios publicados.';

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.campaign_outlined,
            size: 48,
            color: AppColors.outline,
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: _adminPostText(context, size: 14),
          ),
        ],
      ),
    );
  }
}

class _AdminPostFilter extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _AdminPostFilter({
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
      selectedColor: AppColors.primaryContainer,
      labelStyle: _adminPostText(
        context,
        size: 12,
        weight: FontWeight.w600,
        color: selected
            ? AppColors.onPrimaryContainer
            : AppColors.onSurfaceVariant,
      ),
      backgroundColor: AppColors.surfaceContainer,
      side: BorderSide.none,
      showCheckmark: false,
    );
  }
}

class _AdminPostCard extends StatelessWidget {
  final Map<String, dynamic> post;
  final String? token;
  final VoidCallback onDetails;
  final VoidCallback onModerate;

  const _AdminPostCard({
    required this.post,
    required this.token,
    required this.onDetails,
    required this.onModerate,
  });

  @override
  Widget build(BuildContext context) {
    final blocked = post['is_blocked'] == true;
    final urgency = post['urgency'] == 'urgent' ? 'URGENTE' : 'PROGRAMABLE';
    final trade = post['trade'];
    final tradeName =
        (trade is Map ? trade['name'] : null) ??
        post['other_trade'] ??
        'Sin oficio';
    final budget = double.tryParse(post['budget']?.toString() ?? '');
    final user = post['user'] is Map
        ? Map<String, dynamic>.from(post['user'] as Map)
        : <String, dynamic>{};
    final profile = user['client_profile'] is Map
        ? Map<String, dynamic>.from(user['client_profile'] as Map)
        : <String, dynamic>{};
    final clientName =
        '${profile['first_name'] ?? user['name'] ?? 'Cliente'} ${profile['last_name'] ?? ''}'
            .trim();
    final photos = _adminPostList(post['photos']);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: blocked
            ? Border.all(color: AppColors.error.withAlpha(100))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _PostBadge(
                label: urgency,
                color: post['urgency'] == 'urgent'
                    ? AppColors.error
                    : AppColors.secondary,
              ),
              _PostBadge(
                label: tradeName.toString().toUpperCase(),
                color: AppColors.primary,
              ),
              _PostBadge(
                label: blocked
                    ? 'BLOQUEADO'
                    : _statusLabel(post['status']?.toString()),
                color: blocked
                    ? AppColors.error
                    : _statusColor(post['status']?.toString()),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            (post['title'] ?? '').toString(),
            style: _adminPostText(context, size: 18, weight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            (post['description'] ?? '').toString(),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: _adminPostText(
              context,
              size: 13,
              color: AppColors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PostInfoRow(icon: Icons.person_outline, text: clientName),
                const SizedBox(height: 7),
                _PostInfoRow(
                  icon: Icons.location_on_outlined,
                  text: (post['district'] ?? '—').toString(),
                  trailing: Text(
                    budget == null
                        ? 'A cotizar'
                        : 'S/ ${budget == budget.roundToDouble() ? budget.toStringAsFixed(0) : budget.toStringAsFixed(2)}',
                    style: _adminPostText(
                      context,
                      size: 12,
                      weight: FontWeight.w700,
                      color: AppColors.secondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (photos.isNotEmpty && token != null) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 82,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: photos.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) => _PostPhoto(
                  postId: post['id'],
                  photoId: photos[index]['id'],
                  token: token!,
                  size: 82,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: onDetails,
                  icon: const Icon(Icons.visibility_outlined, size: 18),
                  label: const Text('Ver detalles'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: blocked
                    ? OutlinedButton.icon(
                        onPressed: onModerate,
                        icon: const Icon(Icons.lock_open, size: 18),
                        label: const Text('Desbloquear'),
                      )
                    : FilledButton.tonalIcon(
                        onPressed: onModerate,
                        style: FilledButton.styleFrom(
                          foregroundColor: AppColors.error,
                        ),
                        icon: const Icon(Icons.block_outlined, size: 18),
                        label: const Text('Bloquear'),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _statusLabel(String? status) => switch (status) {
    'in_progress' => 'EN PROCESO',
    'closed' => 'CERRADO',
    _ => 'ABIERTO',
  };

  static Color _statusColor(String? status) => switch (status) {
    'in_progress' => AppColors.tertiary,
    'closed' => AppColors.onSurfaceVariant,
    _ => AppColors.primary,
  };
}

class _PostBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _PostBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withAlpha(32),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: _adminPostText(
          context,
          size: 9,
          weight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _PostInfoRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? trailing;

  const _PostInfoRow({required this.icon, required this.text, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.secondary),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: _adminPostText(context, size: 12, weight: FontWeight.w600),
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ],
    );
  }
}

class _PostPhoto extends StatelessWidget {
  final dynamic postId;
  final dynamic photoId;
  final String token;
  final double size;

  const _PostPhoto({
    required this.postId,
    required this.photoId,
    required this.token,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.network(
        '${ApiConfig.baseUrl}/job-posts/$postId/photos/$photoId',
        width: size,
        height: size,
        fit: BoxFit.cover,
        headers: {'Authorization': 'Bearer $token'},
        errorBuilder: (_, _, _) => Container(
          width: size,
          height: size,
          color: AppColors.surfaceContainerHighest,
          alignment: Alignment.center,
          child: const Icon(
            Icons.broken_image_outlined,
            color: AppColors.outline,
          ),
        ),
      ),
    );
  }
}

class _AdminPostDetailsDialog extends StatelessWidget {
  final Map<String, dynamic> post;
  final String? token;

  const _AdminPostDetailsDialog({required this.post, required this.token});

  @override
  Widget build(BuildContext context) {
    final photos = _adminPostList(post['photos']);
    return AlertDialog(
      title: Text((post['title'] ?? 'Anuncio').toString()),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text((post['description'] ?? '').toString()),
              const SizedBox(height: 16),
              Text(
                'Distrito: ${(post['district'] ?? '—')}',
                style: _adminPostText(context, weight: FontWeight.w600),
              ),
              if (photos.isNotEmpty && token != null) ...[
                const SizedBox(height: 16),
                Text(
                  'Fotos del anuncio',
                  style: _adminPostText(context, weight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: photos
                      .map(
                        (photo) => _PostPhoto(
                          postId: post['id'],
                          photoId: photo['id'],
                          token: token!,
                          size: 110,
                        ),
                      )
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}
