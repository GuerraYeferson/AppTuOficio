import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class WorkerRatingStars extends StatelessWidget {
  final double? average;
  final int count;
  final double size;
  final bool showCount;

  const WorkerRatingStars({
    super.key,
    required this.average,
    required this.count,
    this.size = 14,
    this.showCount = true,
  });

  @override
  Widget build(BuildContext context) {
    final rating = count > 0 ? (average ?? 0).clamp(0, 5).toDouble() : 0.0;
    final fullStars = rating.floor();
    final hasHalfStar = rating - fullStars >= 0.5;
    final reviewLabel = count == 1 ? 'reseña' : 'reseñas';

    return Semantics(
      label:
          'Calificación ${rating.toStringAsFixed(1)} de 5, $count $reviewLabel',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ...List.generate(5, (index) {
            final icon = index < fullStars
                ? Icons.star
                : index == fullStars && hasHalfStar
                ? Icons.star_half
                : Icons.star_border;
            return Icon(icon, size: size, color: AppColors.tertiary);
          }),
          const SizedBox(width: 4),
          Text(
            showCount
                ? '${rating.toStringAsFixed(1)} ($count)'
                : '${rating.toStringAsFixed(1)} / 5',
            style: TextStyle(
              color: AppColors.onSurface,
              fontSize: size - 2,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class WorkerReviewsSection extends StatelessWidget {
  final List<Map<String, dynamic>> reviews;

  const WorkerReviewsSection({super.key, required this.reviews});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.rate_review_outlined,
                size: 18,
                color: AppColors.secondary,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Reseñas de clientes',
                  style: TextStyle(
                    color: AppColors.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${reviews.length}',
                style: const TextStyle(
                  color: AppColors.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (reviews.isEmpty)
            const Text(
              'Este trabajador aún no tiene reseñas.',
              style: TextStyle(color: AppColors.onSurfaceVariant, fontSize: 12),
            )
          else
            ...reviews.indexed.map((entry) {
              final (index, review) = entry;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (index > 0) ...[
                    const SizedBox(height: 10),
                    const Divider(
                      height: 1,
                      color: AppColors.surfaceContainerHigh,
                    ),
                    const SizedBox(height: 10),
                  ],
                  _WorkerReviewItem(review: review),
                ],
              );
            }),
        ],
      ),
    );
  }
}

class _WorkerReviewItem extends StatelessWidget {
  final Map<String, dynamic> review;

  const _WorkerReviewItem({required this.review});

  @override
  Widget build(BuildContext context) {
    final client = _asMap(review['client']);
    final profile = _asMap(client['client_profile']);
    final profileName =
        '${profile['first_name'] ?? ''} ${profile['last_name'] ?? ''}'.trim();
    final clientName = profileName.isNotEmpty
        ? profileName
        : (client['name'] ?? 'Cliente').toString();
    final rating = (review['rating'] as num?)?.toDouble() ?? 0;
    final comment = (review['comment'] ?? '').toString().trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          clientName,
          style: const TextStyle(
            color: AppColors.onSurface,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        WorkerRatingStars(
          average: rating,
          count: 1,
          size: 15,
          showCount: false,
        ),
        const SizedBox(height: 6),
        Text(
          comment.isEmpty ? 'El cliente no dejó un comentario.' : comment,
          style: const TextStyle(
            color: AppColors.onSurfaceVariant,
            fontSize: 12,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

Map<String, dynamic> _asMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return {};
}
