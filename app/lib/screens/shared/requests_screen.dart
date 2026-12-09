import 'package:flutter/material.dart';

import '../client/client_worker_profile_screen.dart';
import '../../services/api_service.dart';
import '../../theme/app_colors.dart';
import 'conversation_screen.dart';

class RequestsScreen extends StatefulWidget {
  final bool isClient;

  const RequestsScreen({super.key, required this.isClient});

  @override
  State<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsScreen> {
  String _folder = 'received';
  bool _loading = true;
  bool _loadError = false;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool _working = false;
  int _page = 1;
  List<Map<String, dynamic>> _requests = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool loadMore = false}) async {
    if (loadMore && (_loadingMore || !_hasMore)) return;
    setState(() {
      if (loadMore) {
        _loadingMore = true;
      } else {
        _loading = true;
        _loadError = false;
      }
    });
    final response = await ApiService.get(
      '/requests',
      query: {'folder': _folder, 'page': '${loadMore ? _page + 1 : 1}'},
    );
    if (!mounted) return;
    if (!response.ok) {
      setState(() {
        if (loadMore) {
          _loadingMore = false;
        } else {
          _loading = false;
          _loadError = true;
        }
      });
      if (loadMore) _showMessage(response.message);
      return;
    }

    final data = response.data['data'];
    final requests = data is List
        ? data.whereType<Map>().map(Map<String, dynamic>.from).toList()
        : <Map<String, dynamic>>[];
    setState(() {
      _requests = loadMore ? [..._requests, ...requests] : requests;
      _page = loadMore ? _page + 1 : 1;
      _hasMore = response.data['next_page_url'] != null;
      _loading = false;
      _loadingMore = false;
    });
  }

  Future<void> _selectFolder(String folder) async {
    if (_folder == folder) return;
    setState(() {
      _folder = folder;
      _requests = [];
    });
    await _load();
  }

  Future<void> _respond(Map<String, dynamic> request, String action) async {
    setState(() => _working = true);
    final response = await ApiService.post(
      '/requests/${request['id']}/respond',
      body: {'action': action},
    );
    if (!mounted) return;
    setState(() => _working = false);
    _showMessage(response.message);
    if (response.ok) await _load();
  }

  Future<void> _completeJob(Map<String, dynamic> request) async {
    final isDirectContact = request['type'] == 'contact';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Marcar el trabajo como terminado?'),
        content: Text(
          isDirectContact
              ? 'La contratación se marcará como terminada y podrás calificar '
                    'al trabajador.'
              : 'El anuncio se cerrará y podrás calificar al trabajador. '
                    'Esta acción no vuelve a abrir el anuncio.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sí, terminar'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() => _working = true);
    final response = await ApiService.post(
      '/requests/${request['id']}/complete',
      body: {},
    );
    if (!mounted) return;
    setState(() => _working = false);
    _showMessage(response.message);
    if (response.ok) {
      await _load();
      if (mounted) await _rateWorker(request);
    }
  }

  Future<void> _openConversation(Map<String, dynamic> request) async {
    final conversation = request['conversation'];
    if (conversation is! Map || conversation['id'] == null) {
      _showMessage('No se encontró el chat de esta contratación.');
      return;
    }
    final post = _map(request['job_post']);
    final worker = _map(request['worker_profile']);
    final client = request['type'] == 'contact'
        ? _map(_map(request['client'])['client_profile'])
        : _map(_map(post['user'])['client_profile']);
    final clientUser = _map(request['client']);
    final name = widget.isClient
        ? '${worker['first_name'] ?? ''} ${worker['last_name'] ?? ''}'.trim()
        : ('${client['first_name'] ?? ''} ${client['last_name'] ?? ''}'
                  .trim()
                  .isNotEmpty
              ? '${client['first_name'] ?? ''} ${client['last_name'] ?? ''}'
                    .trim()
              : (clientUser['name'] ?? '').toString());
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ConversationScreen(
          conversationId: (conversation['id'] as num).toInt(),
          title: name.isEmpty ? 'Chat de contratación' : name,
          jobTitle: (post['title'] ?? 'Contacto directo').toString(),
        ),
      ),
    );
  }

  Future<void> _hireWorker(Map<String, dynamic> request) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Confirmar la contratación?'),
        content: const Text(
          'Confirma solo cuando hayas acordado el trabajo con el trabajador. '
          'Después podrás marcarlo como terminado y dejar una reseña.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver al chat'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar contratación'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() => _working = true);
    final response = await ApiService.post(
      '/requests/${request['id']}/hire',
      body: {},
    );
    if (!mounted) return;
    setState(() => _working = false);
    _showMessage(response.message);
    if (response.ok) await _load();
  }

  Future<void> _openWorkerProfile(Map<String, dynamic> request) async {
    final worker = _map(request['worker_profile']);
    final id = worker['id'];
    if (id == null) return;

    final response = await ApiService.get('/workers/$id');
    if (!mounted) return;
    if (!response.ok) {
      _showMessage(response.message);
      return;
    }

    final details = _map(response.data['worker']);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ClientWorkerProfileScreen(worker: details),
      ),
    );
  }

  Future<void> _rateWorker(Map<String, dynamic> request) async {
    final draft = await showDialog<_ReviewDraft>(
      context: context,
      builder: (_) => const _RateWorkerDialog(),
    );
    if (!mounted || draft == null) return;

    setState(() => _working = true);
    final response = await ApiService.post(
      '/requests/${request['id']}/review',
      body: {'rating': draft.rating, 'comment': draft.comment},
    );
    if (!mounted) return;
    setState(() => _working = false);
    _showMessage(response.message);
    if (response.ok) await _load();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  static Map<String, dynamic> _map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : {};

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Text(
            'Gestiona postulaciones, invitaciones y contactos directos desde aquí.',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'received',
                icon: Icon(Icons.inbox_outlined),
                label: Text('Recibidas'),
              ),
              ButtonSegment(
                value: 'sent',
                icon: Icon(Icons.outbox_outlined),
                label: Text('Enviadas'),
              ),
            ],
            selected: {_folder},
            onSelectionChanged: (value) => _selectFolder(value.first),
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(36),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_loadError)
            _EmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'No se pudieron cargar las solicitudes',
              message: 'Comprueba la conexión y vuelve a intentarlo.',
              actionLabel: 'Reintentar',
              onAction: _load,
            )
          else if (_requests.isEmpty)
            _EmptyState(
              icon: Icons.inbox_outlined,
              title: _folder == 'received'
                  ? 'Aún no tienes solicitudes recibidas'
                  : 'Aún no has enviado solicitudes',
              message: widget.isClient
                  ? 'Aquí aparecerán las postulaciones, invitaciones y contactos directos que envíes.'
                  : 'Aquí aparecerán las invitaciones, contactos directos y tus postulaciones a anuncios.',
            )
          else
            ..._requests.map(_buildRequestCard),
          if (!_loading && _hasMore)
            Center(
              child: _loadingMore
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: CircularProgressIndicator(),
                    )
                  : TextButton(
                      onPressed: () => _load(loadMore: true),
                      child: const Text('Cargar más solicitudes'),
                    ),
            ),
        ],
      ),
    );
  }

  String _initials(String name) {
    final parts = name
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2);
    final initials = parts.map((part) => part[0].toUpperCase()).join();
    return initials.isEmpty ? '?' : initials;
  }

  String _experienceLabel(dynamic value) {
    final years = (value as num?)?.toInt() ?? 0;
    return years == 1 ? '1 año de experiencia' : '$years años de experiencia';
  }

  Widget _buildRequestCard(Map<String, dynamic> request) {
    final post = _map(request['job_post']);
    final worker = _map(request['worker_profile']);
    final isDirectContact = request['type'] == 'contact';
    final clientUser = _map(request['client']);
    final profile = isDirectContact
        ? _map(clientUser['client_profile'])
        : _map(_map(post['user'])['client_profile']);
    final type = (request['type'] ?? '').toString();
    final status = (request['status'] ?? '').toString();
    final postStatus = (post['status'] ?? '').toString();
    final isHired = request['hired_at'] != null;
    final isCompleted =
        status == 'completed' ||
        request['completed_at'] != null ||
        (!isDirectContact && postStatus == 'closed');
    final cardStatus = isDirectContact
        ? isCompleted
              ? 'completed'
              : isHired
              ? 'in_progress'
              : status == 'accepted'
              ? 'contacting'
              : status
        : status == 'accepted'
        ? switch (postStatus) {
            'in_progress' => 'in_progress',
            'closed' => 'completed',
            _ => status,
          }
        : status;
    final review = _map(request['worker_review']);
    final isIncoming = _folder == 'received';
    final personName = widget.isClient
        ? '${worker['first_name'] ?? ''} ${worker['last_name'] ?? ''}'.trim()
        : ('${profile['first_name'] ?? ''} ${profile['last_name'] ?? ''}'
                  .trim()
                  .isNotEmpty
              ? '${profile['first_name'] ?? ''} ${profile['last_name'] ?? ''}'
                    .trim()
              : (clientUser['name'] ?? '').toString());
    final kindLabel = isDirectContact
        ? 'Contacto directo'
        : type == 'application'
        ? 'Postulación'
        : 'Invitación';
    final statusLabel = switch (cardStatus) {
      'pending' => 'Pendiente',
      'accepted' => 'Aceptada',
      'contacting' => 'Chat abierto',
      'in_progress' => 'En proceso',
      'rejected' => 'Rechazada',
      'cancelled' => 'Cancelada',
      'closed' => 'Cerrada',
      'completed' => 'Terminada',
      _ => status,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: AppColors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    (post['title'] ?? 'Contacto directo').toString(),
                    style: const TextStyle(
                      color: AppColors.onSurface,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                _StatusChip(label: statusLabel, status: cardStatus),
              ],
            ),
            const SizedBox(height: 6),
            if (widget.isClient) ...[
              InkWell(
                onTap: () => _openWorkerProfile(request),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: AppColors.surfaceContainerHigh,
                        child: Text(
                          _initials(personName),
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              personName.isEmpty
                                  ? 'Ver perfil del trabajador'
                                  : personName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.secondary,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _experienceLabel(worker['years_experience']),
                              style: const TextStyle(
                                color: AppColors.onSurfaceVariant,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.open_in_new,
                        size: 14,
                        color: AppColors.secondary,
                      ),
                    ],
                  ),
                ),
              ),
              _WorkerRatingSummary(worker: worker),
              Text(
                '$kindLabel${isIncoming ? '' : ' enviada'}',
                style: const TextStyle(
                  color: AppColors.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
            ] else
              Text(
                '${isIncoming ? (personName.isEmpty ? 'Usuario' : personName) : 'Para ${personName.isEmpty ? 'usuario' : personName}'} · $kindLabel',
                style: const TextStyle(
                  color: AppColors.secondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            if ((request['message'] ?? '').toString().trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                request['message'].toString(),
                style: const TextStyle(
                  color: AppColors.onSurfaceVariant,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: 10),
            if (status == 'pending' && isIncoming)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _working
                          ? null
                          : () => _respond(request, 'reject'),
                      child: const Text('Rechazar'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: _working
                          ? null
                          : () => _respond(request, 'accept'),
                      child: const Text('Aceptar'),
                    ),
                  ),
                ],
              )
            else if (status == 'pending')
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _working
                      ? null
                      : () => _respond(request, 'cancel'),
                  child: const Text('Cancelar solicitud'),
                ),
              )
            else if (status == 'accepted') ...[
              if (widget.isClient && isDirectContact && !isHired)
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    onPressed: _working ? null : () => _hireWorker(request),
                    icon: const Icon(Icons.handshake_outlined),
                    label: const Text('Contratar trabajador'),
                  ),
                ),
              if (widget.isClient &&
                  (isDirectContact ? isHired : postStatus == 'in_progress'))
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    onPressed: _working ? null : () => _completeJob(request),
                    icon: const Icon(Icons.task_alt_outlined),
                    label: const Text('Marcar como terminado'),
                  ),
                ),
            ],
            if (widget.isClient && isCompleted) ...[
              if (review.isNotEmpty)
                _WorkerRatingSummary(
                  worker: {
                    'reviews_avg_rating': review['rating'],
                    'reviews_count': 1,
                  },
                  leadingText: 'Tu calificación:',
                )
              else
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    onPressed: _working ? null : () => _rateWorker(request),
                    icon: const Icon(Icons.star_outline),
                    label: const Text('Calificar trabajador'),
                  ),
                ),
            ],
            if (status == 'accepted' || isCompleted)
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: () => _openConversation(request),
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('Abrir chat'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WorkerRatingSummary extends StatelessWidget {
  final Map<String, dynamic> worker;
  final String? leadingText;

  const _WorkerRatingSummary({required this.worker, this.leadingText});

  @override
  Widget build(BuildContext context) {
    final rating = double.tryParse(
      worker['reviews_avg_rating']?.toString() ?? '',
    );
    final count = (worker['reviews_count'] as num?)?.toInt() ?? 0;
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leadingText != null)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Text(
                leadingText!,
                style: const TextStyle(
                  color: AppColors.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
            ),
          if (rating == null)
            const Text(
              'Sin calificaciones',
              style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 11),
            )
          else ...[
            ...List.generate(
              5,
              (index) => Icon(
                index < rating.round() ? Icons.star : Icons.star_border,
                size: 15,
                color: AppColors.tertiary,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              '${rating.toStringAsFixed(1)} ($count)',
              style: const TextStyle(
                color: AppColors.onSurface,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReviewDraft {
  final int rating;
  final String comment;

  const _ReviewDraft({required this.rating, required this.comment});
}

class _RateWorkerDialog extends StatefulWidget {
  const _RateWorkerDialog();

  @override
  State<_RateWorkerDialog> createState() => _RateWorkerDialogState();
}

class _RateWorkerDialogState extends State<_RateWorkerDialog> {
  final _commentController = TextEditingController();
  int _rating = 5;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Calificar trabajador'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Tu calificación ayudará a otros clientes.'),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              5,
              (index) => IconButton(
                tooltip: '${index + 1} estrellas',
                onPressed: () => setState(() => _rating = index + 1),
                color: AppColors.tertiary,
                icon: Icon(index < _rating ? Icons.star : Icons.star_border),
              ),
            ),
          ),
          TextField(
            controller: _commentController,
            maxLength: 1000,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Comentario (opcional)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            _ReviewDraft(
              rating: _rating,
              comment: _commentController.text.trim(),
            ),
          ),
          child: const Text('Enviar calificación'),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final String status;

  const _StatusChip({required this.label, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = status == 'accepted' || status == 'in_progress'
        ? AppColors.secondary
        : status == 'pending'
        ? AppColors.tertiary
        : AppColors.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(28),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 38, horizontal: 18),
      child: Column(
        children: [
          Icon(icon, size: 44, color: AppColors.outline),
          const SizedBox(height: 12),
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
            const SizedBox(height: 12),
            FilledButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}
