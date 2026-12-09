import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../widgets/worker_reviews.dart';

class ClientWorkerProfileScreen extends StatelessWidget {
  final Map<String, dynamic> worker;
  final VoidCallback? onContact;

  const ClientWorkerProfileScreen({
    super.key,
    required this.worker,
    this.onContact,
  });

  String get _name =>
      '${worker['first_name'] ?? ''} ${worker['last_name'] ?? ''}'.trim();

  List<Map<String, dynamic>> get _trades {
    final value = worker['trades'];
    if (value is! List) return [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  List<String> get _otherTrades => (worker['other_trades'] ?? '')
      .toString()
      .split(',')
      .map((trade) => trade.trim())
      .where((trade) => trade.isNotEmpty)
      .toList();

  List<String> get _districts {
    final value = worker['district'];
    if (value is List) {
      return value.map((district) => district.toString()).toList();
    }
    if (value == null || value.toString().isEmpty) {
      return [];
    }
    return [value.toString()];
  }

  List<String> get _allTrades => [
    ..._trades.map((trade) => (trade['name'] ?? '').toString()),
    ..._otherTrades,
  ];

  List<Map<String, dynamic>> get _reviews {
    final value = worker['reviews'];
    if (value is! List) return [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  String get _initials {
    return _name
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();
  }

  @override
  Widget build(BuildContext context) {
    final years = (worker['years_experience'] as num?)?.toInt() ?? 0;
    final isAvailable = worker['is_available'] == true;
    final description = (worker['description'] ?? '').toString().trim();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: const Text(
          'Perfil Trabajador',
          style: TextStyle(
            color: AppColors.onSurface,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: IconButton(
          tooltip: 'Volver',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHero(isAvailable),
              if (isAvailable && onContact != null) ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: onContact,
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('Contactar trabajador'),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _ExperienceCard(years: years)),
                  const SizedBox(width: 9),
                  Expanded(child: _ReviewsCard(worker: worker)),
                ],
              ),
              const SizedBox(height: 10),
              WorkerReviewsSection(reviews: _reviews),
              const SizedBox(height: 10),
              _ProfileSection(
                icon: Icons.engineering_outlined,
                title: 'Perfil Profesional',
                child: Text(
                  description.isEmpty
                      ? 'Este trabajador aún no agregó una descripción.'
                      : description,
                  style: const TextStyle(
                    color: AppColors.onSurfaceVariant,
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              _ProfileSection(
                icon: Icons.location_on_outlined,
                title: 'Zona de Cobertura',
                child: _districts.isEmpty
                    ? const Text(
                        'No se especificaron distritos de atención.',
                        style: TextStyle(
                          color: AppColors.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      )
                    : Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: _districts
                            .map((district) => _DistrictChip(label: district))
                            .toList(),
                      ),
              ),
              const SizedBox(height: 16),
              const _PortfolioPlaceholder(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHero(bool isAvailable) {
    final trades = _allTrades;
    final availabilityColor = isAvailable
        ? AppColors.secondary
        : AppColors.outline;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 17),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(17),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryContainer.withAlpha(25),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              CircleAvatar(
                radius: 39,
                backgroundColor: AppColors.surfaceContainerHigh,
                child: Text(
                  _initials.isEmpty ? '?' : _initials,
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Positioned(
                right: 2,
                bottom: 3,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: availabilityColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.surfaceContainer,
                      width: 3,
                    ),
                  ),
                  child: const SizedBox(width: 16, height: 16),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _name.isEmpty ? 'Trabajador' : _name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.onSurface,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: availabilityColor.withAlpha(20),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              isAvailable ? 'DISPONIBLE' : 'NO DISPONIBLE',
              style: TextStyle(
                color: availabilityColor,
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
              ),
            ),
          ),
          if (trades.isNotEmpty) ...[
            const SizedBox(height: 9),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: trades
                  .map((trade) => _TradeBadge(label: trade))
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _ExperienceCard extends StatelessWidget {
  final int years;

  const _ExperienceCard({required this.years});

  @override
  Widget build(BuildContext context) {
    return _StatCard(
      title: 'Experiencia',
      icon: Icons.workspace_premium_outlined,
      iconColor: AppColors.primary,
      value: years == 1 ? '1 año' : '$years años',
      caption: 'Trayectoria profesional',
    );
  }
}

class _ReviewsCard extends StatelessWidget {
  final Map<String, dynamic> worker;

  const _ReviewsCard({required this.worker});

  @override
  Widget build(BuildContext context) {
    final rating = double.tryParse(
      worker['reviews_avg_rating']?.toString() ?? '',
    );
    final count = (worker['reviews_count'] as num?)?.toInt() ?? 0;
    return _StatCard(
      title: 'Valoración',
      icon: Icons.star,
      iconColor: AppColors.tertiary,
      value: rating == null ? '0.0 / 5' : '${rating.toStringAsFixed(1)} / 5',
      caption: count == 0
          ? 'Aún sin reseñas'
          : '$count ${count == 1 ? 'reseña' : 'reseñas'}',
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconColor;
  final String value;
  final String caption;

  const _StatCard({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 103),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.onSurfaceVariant,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Icon(icon, size: 17, color: iconColor),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.onSurface,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.onSurfaceVariant,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileSection extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget child;

  const _ProfileSection({
    required this.icon,
    required this.title,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.secondary),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.onSurface,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          child,
        ],
      ),
    );
  }
}

class _DistrictChip extends StatelessWidget {
  final String label;

  const _DistrictChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.circle, size: 5, color: AppColors.secondary),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.onSurface,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _TradeBadge extends StatelessWidget {
  final String label;

  const _TradeBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppColors.onSurface,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _PortfolioPlaceholder extends StatelessWidget {
  const _PortfolioPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.photo_library_outlined,
              size: 19,
              color: AppColors.secondary,
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Trabajos Realizados',
                style: TextStyle(
                  color: AppColors.onSurface,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              '0 proyectos',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: AppColors.onSurfaceVariant, fontSize: 9),
            ),
          ],
        ),
        const SizedBox(height: 9),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainer,
            borderRadius: BorderRadius.circular(13),
          ),
          child: const Text(
            'Este trabajador aún no ha publicado proyectos.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.onSurfaceVariant,
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}
