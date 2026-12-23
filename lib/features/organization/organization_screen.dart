import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/organization.dart';
import '../../core/providers/kodus_providers.dart';
import '../../ui/kodus_colors.dart';
import '../../ui/widgets/common.dart';

/// Repositorios de la organización: equipos y repositorios conectados a
/// Kodus, con selección de equipo y búsqueda local.
class OrganizationScreen extends ConsumerStatefulWidget {
  const OrganizationScreen({super.key});

  @override
  ConsumerState<OrganizationScreen> createState() => _OrganizationScreenState();
}

class _OrganizationScreenState extends ConsumerState<OrganizationScreen> {
  String? _selectedTeamId;
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh(String? teamId) async {
    ref.invalidate(teamsProvider);
    if (teamId != null) ref.invalidate(teamRepositoriesProvider(teamId));
    await ref.read(teamsProvider.future).catchError((_) => const <Team>[]);
    if (teamId != null) {
      await ref
          .read(teamRepositoriesProvider(teamId).future)
          .catchError((_) => const <CodeRepository>[]);
    }
  }

  Future<void> _openUrl(String? raw) async {
    if (raw == null || raw.isEmpty) return;
    final uri = Uri.tryParse(raw);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      return;
    }
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir el enlace')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final teamsAsync = ref.watch(teamsProvider);
    final teams = teamsAsync.valueOrNull ?? const <Team>[];
    final selectedTeam = teams.isEmpty
        ? null
        : teams.firstWhere(
            (t) => t.id == _selectedTeamId,
            orElse: () => teams.first,
          );
    final selectedId = selectedTeam?.id;
    final reposAsync = selectedId == null
        ? null
        : ref.watch(teamRepositoriesProvider(selectedId));
    final repos = reposAsync?.valueOrNull;
    final query = _searchController.text.trim().toLowerCase();
    final visibleRepos = repos
        ?.where((r) {
          if (query.isEmpty) return true;
          return '${r.fullName} ${r.name} ${r.language ?? ''}'
              .toLowerCase()
              .contains(query);
        })
        .toList()
      ?..sort((a, b) => a.fullName.compareTo(b.fullName));

    return RefreshIndicator(
      color: KodusColors.accent,
      backgroundColor: KodusColors.cardLv2,
      onRefresh: () => _refresh(selectedId),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ScreenHeader(
                  eyebrow: 'Organización',
                  title: 'Repositorios',
                  count: visibleRepos == null ? null : '${visibleRepos.length}',
                  subtitle:
                      'Equipos de la organización y repositorios conectados a Kodus.',
                  actions: [
                    IconButton(
                      tooltip: 'Actualizar',
                      onPressed: () => _refresh(selectedId),
                      icon: const Icon(Icons.refresh, size: 18),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints.tightFor(
                        width: 34,
                        height: 34,
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (teamsAsync.isLoading && !teamsAsync.hasValue)
                        const LoadingPanel(rows: 3)
                      else if (teamsAsync.hasError && !teamsAsync.hasValue)
                        ErrorPanel(
                          message: 'No se pudo cargar la organización',
                          detail: teamsAsync.error.toString(),
                          onRetry: () => _refresh(selectedId),
                        )
                      else if (teams.isEmpty)
                        EmptyState(
                          icon: Icons.groups_outlined,
                          title: 'Sin equipos',
                          detail:
                              'Crea un equipo en el panel web para conectar repositorios a Kodus.',
                          actionLabel: 'Actualizar',
                          onAction: () => _refresh(selectedId),
                        )
                      else ...[
                        if (teams.length > 1) ...[
                          KPanel(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const _FieldLabel('Equipo'),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final team in teams)
                                      FilterButton(
                                        label: team.name,
                                        icon: Icons.groups_outlined,
                                        active: team.id == selectedId,
                                        onTap: () => setState(
                                          () => _selectedTeamId = team.id,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (repos != null && repos.isNotEmpty) ...[
                          _RepoSummaryGrid(
                            repos: repos,
                            teamName: selectedTeam?.name,
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _searchController,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText:
                                  'Buscar repositorio por nombre o lenguaje…',
                              prefixIcon: const Icon(Icons.search, size: 17),
                              suffixIcon: _searchController.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Limpiar búsqueda',
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() {});
                                      },
                                      icon: const Icon(Icons.close, size: 16),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        if (reposAsync != null &&
                            reposAsync.isLoading &&
                            !reposAsync.hasValue)
                          const LoadingPanel(rows: 4)
                        else if (reposAsync != null &&
                            reposAsync.hasError &&
                            !reposAsync.hasValue)
                          ErrorPanel(
                            message:
                                'No se pudieron cargar los repositorios',
                            detail: reposAsync.error.toString(),
                            onRetry: () =>
                                ref.invalidate(teamRepositoriesProvider(selectedId!)),
                          )
                        else if (repos != null && repos.isEmpty)
                          EmptyState(
                            icon: Icons.folder_off_outlined,
                            title: 'Sin repositorios seleccionados',
                            detail:
                                'El equipo no tiene repositorios conectados todavía.',
                            actionLabel: 'Actualizar',
                            onAction: () => _refresh(selectedId),
                          )
                        else if (visibleRepos != null &&
                            visibleRepos.isEmpty)
                          EmptyState(
                            icon: Icons.search_off,
                            title: 'Sin coincidencias',
                            detail:
                                'Ningún repositorio coincide con la búsqueda.',
                            compact: true,
                          )
                        else if (visibleRepos != null)
                          ...visibleRepos.map(
                            (repo) => Padding(
                              padding: const EdgeInsets.only(bottom: 7),
                              child: _RepoCard(
                                repo: repo,
                                onOpen: repo.httpUrl == null
                                    ? null
                                    : () => _openUrl(repo.httpUrl),
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: KodusColors.textDim,
        letterSpacing: 1.1,
        fontWeight: FontWeight.w700,
        fontSize: 9.5,
      ),
    );
  }
}

class _RepoSummaryGrid extends StatelessWidget {
  const _RepoSummaryGrid({required this.repos, this.teamName});

  final List<CodeRepository> repos;
  final String? teamName;

  @override
  Widget build(BuildContext context) {
    final active = repos.where((r) => r.selected).length;
    final languages = repos
        .map((r) => r.language)
        .whereType<String>()
        .where((l) => l.isNotEmpty)
        .toSet()
        .length;
    return ResponsiveGrid(
      minItemWidth: 140,
      children: [
        StatCard(
          icon: Icons.folder_copy_outlined,
          label: 'Repositorios',
          value: '${repos.length}',
          detail: teamName == null ? null : 'Equipo $teamName',
        ),
        StatCard(
          icon: Icons.check_circle_outline,
          label: 'Activos',
          value: '$active',
          accent: KodusColors.green,
          detail: 'Seleccionados para review',
        ),
        StatCard(
          icon: Icons.code,
          label: 'Lenguajes',
          value: '$languages',
          accent: KodusColors.info,
          detail: 'Detectados en el equipo',
        ),
      ],
    );
  }
}

class _RepoCard extends StatelessWidget {
  const _RepoCard({required this.repo, this.onOpen});

  final CodeRepository repo;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return KPanel(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: repo.selected
                  ? KodusColors.accentSoft
                  : KodusColors.cardLv2,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: repo.selected
                    ? KodusColors.accent.withValues(alpha: 0.3)
                    : KodusColors.border,
              ),
            ),
            child: Icon(
              Icons.folder_outlined,
              size: 16,
              color: repo.selected ? KodusColors.accent : KodusColors.textDim,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        repo.fullName.isEmpty ? repo.name : repo.fullName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: KodusColors.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (repo.selected)
                      const StatusBadge(
                        label: 'Activo',
                        color: KodusColors.green,
                        dense: true,
                      )
                    else
                      const StatusBadge(
                        label: 'Inactivo',
                        color: KodusColors.textDim,
                        dense: true,
                      ),
                    if (onOpen != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 2),
                        child: IconButton(
                          tooltip: 'Abrir repositorio',
                          onPressed: onOpen,
                          icon: const Icon(Icons.open_in_new, size: 15),
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints.tightFor(
                            width: 28,
                            height: 28,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (repo.language != null && repo.language!.isNotEmpty)
                      MetaChip(icon: Icons.code, label: repo.language!),
                    if (repo.defaultBranch != null &&
                        repo.defaultBranch!.isNotEmpty)
                      MetaChip(
                        icon: Icons.call_split,
                        label: repo.defaultBranch!,
                      ),
                    if (repo.visibility != null &&
                        repo.visibility!.isNotEmpty)
                      MetaChip(
                        icon: repo.visibility!.toLowerCase() == 'private'
                            ? Icons.lock_outline
                            : Icons.public,
                        label: repo.visibility!,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
