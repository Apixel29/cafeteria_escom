import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

class AdminResumen extends StatelessWidget {
  final String titulo;
  final String subtitulo;
  final String descripcion;
  final IconData icono;
  final List<(String, int, IconData, Color)> indicadores;
  final int? indicadorSeleccionado;
  final ValueChanged<int>? onIndicadorSeleccionado;
  final bool compacto;

  const AdminResumen({
    super.key,
    required this.titulo,
    required this.subtitulo,
    required this.descripcion,
    required this.icono,
    required this.indicadores,
    this.indicadorSeleccionado,
    this.onIndicadorSeleccionado,
    this.compacto = false,
  });

  Widget _buildCompacto(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Resumen general',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final escala = MediaQuery.textScalerOf(context).scale(1);

            final columnas =
                constraints.maxWidth >= 320 && escala <= 1.2 ? 4 : 2;

            return GridView.count(
              crossAxisCount: columnas,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              mainAxisExtent: escala > 1.2 ? 100 * escala : 78,
              children: [
                for (final (index, item) in indicadores.indexed)
                  Card(
                    color: AppColors.surfaceOf(context),
                    surfaceTintColor: Colors.transparent,
                    margin: EdgeInsets.zero,
                    elevation: 0,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: indicadorSeleccionado == index
                            ? item.$4
                            : AppColors.dividerOf(context),
                        width: indicadorSeleccionado == index ? 1.5 : 1,
                      ),
                    ),
                    child: InkWell(
                      onTap: onIndicadorSeleccionado == null
                          ? null
                          : () => onIndicadorSeleccionado!(index),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  item.$3,
                                  color: item.$4,
                                  size: 17,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Text(
                                      '${item.$2}',
                                      style: TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.bold,
                                        color: item.$4,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              item.$1,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (compacto) {
      return _buildCompacto(context);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [
                AppColors.primaryDark,
                AppColors.primary,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icono,
                color: Colors.white,
                size: 34,
              ),
              const SizedBox(height: 12),
              Text(
                titulo,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitulo,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                descripcion,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Resumen general',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          mainAxisExtent: 110,
          children: [
            for (final (index, item) in indicadores.indexed)
              Card(
                color: AppColors.surfaceOf(context),
                margin: EdgeInsets.zero,
                elevation: 0,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: indicadorSeleccionado == index
                        ? item.$4
                        : AppColors.dividerOf(context),
                    width: indicadorSeleccionado == index ? 2 : 1,
                  ),
                ),
                child: InkWell(
                  onTap: onIndicadorSeleccionado == null
                      ? null
                      : () => onIndicadorSeleccionado!(index),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              item.$3,
                              color: item.$4,
                              size: 26,
                            ),
                            const Spacer(),
                            Text(
                              '${item.$2}',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                                color: item.$4,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          item.$1,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
