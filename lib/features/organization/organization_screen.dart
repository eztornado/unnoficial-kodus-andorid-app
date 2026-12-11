import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/organization.dart';
import '../../core/storage/session_controller.dart';

/// Organización: equipos y repositorios conectados (lectura).
class OrganizationScreen extends ConsumerStatefulWidget {
  const OrganizationScreen({super.key});

  @override
  ConsumerState<OrganizationScreen> createState() => _OrganizationScreenState();
}

class _OrganizationScreenState extends ConsumerState<OrganizationScreen> {
  late Future<List<Team>?> _teams;
  String? _selectedTeamId;
  Future<List<CodeRepository>?>? _repos;

  @override
  void initState() {
    super.initState();
    _teams = _loadTeams();
  }

  Future<List<Team>?> _loadTeams() async {
    final api = ref.read(apiClientProvider);
    if (api == null) return null;
    final teams = await api.fetchTeams();
    if (!mounted) return teams;
    if (teams.isNotEmpty) {
      // Conserva la selección manual del usuario por ID (no por identidad de
      // objeto: la recarga crea instancias nuevas y el DropdownButton
      // compararía por == y rompería — review Kody, PR #12).
      final previousId = _selectedTeamId;
      final exists = previousId != null && teams.any((t) => t.id == previousId);
      if (exists) {
        setState(() => _selectedTeamId = previousId);
      } else {
        setState(() {
          _selectedTeamId = teams.first.id;
          _repos = api.fetchSelectedRepositories(teams.first.id);
        });
      }
    }
    return teams;
  }

  void _selectTeam(String teamId) {
    if (teamId == _selectedTeamId) return;
    _loadReposFor(teamId);
  }

  void _loadReposFor(String teamId) {
    final api = ref.read(apiClientProvider);
    if (api == null) return;
    setState(() {
      _selectedTeamId = teamId;
      _repos = api.fetchSelectedRepositories(teamId);
    });
  }

  void _retryRepos() {
    final teamId = _selectedTeamId;
    if (teamId != null) _loadReposFor(teamId);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Organización')),
      body: FutureBuilder<List<Team>?>(
        future: _teams,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Icon(
                  Icons.cloud_off_outlined,
                  size: 56,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 16),
                Text(
                  'No se pudo cargar la organización',
                  style: theme.textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  snapshot.error.toString(),
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Center(
                  child: FilledButton.icon(
                    onPressed: () => setState(() => _teams = _loadTeams()),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Reintentar'),
                  ),
                ),
              ],
            );
          }
          final teams = snapshot.data ?? const <Team>[];
          if (teams.isEmpty) {
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Icon(
                  Icons.groups_outlined,
                  size: 56,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 16),
                Text(
                  'Sin equipos',
                  style: theme.textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
              ],
            );
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (teams.length > 1)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.groups_outlined),
                    title: const Text('Equipo'),
                    trailing: DropdownButton<String>(
                      value: _selectedTeamId,
                      items: [
                        for (final t in teams)
                          DropdownMenuItem(value: t.id, child: Text(t.name)),
                      ],
                      onChanged: (id) => id != null ? _selectTeam(id) : null,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Text(
                'Repositorios conectados',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              FutureBuilder<List<CodeRepository>?>(
                future: _repos,
                builder: (context, repoSnapshot) {
                  if (repoSnapshot.connectionState ==
                      ConnectionState.waiting) {
                    return const Card(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    );
                  }
                  if (repoSnapshot.hasError) {
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            Icon(
                              Icons.error_outline,
                              size: 32,
                              color: theme.colorScheme.error,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'No se pudieron cargar los repositorios',
                              style: theme.textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 8),
                            FilledButton.tonal(
                              onPressed: _retryRepos,
                              child: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  final repos =
                      (repoSnapshot.data ?? const <CodeRepository>[])
                        ..sort(
                          (a, b) => a.fullName.compareTo(b.fullName),
                        );
                  if (repos.isEmpty) {
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Sin repositorios seleccionados para este equipo.',
                          style: theme.textTheme.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final repo in repos)
                          ListTile(
                            leading: Icon(
                              Icons.folder_outlined,
                              color: repo.selected
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                            title: Text(
                              repo.fullName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              [
                                if (repo.language != null) repo.language!,
                                if (repo.defaultBranch != null)
                                  repo.defaultBranch!,
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: repo.selected
                                ? Chip(
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: theme
                                        .colorScheme.primaryContainer,
                                    label: Text(
                                      'ACTIVO',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme.onPrimaryContainer,
                                          ),
                                    ),
                                  )
                                : null,
                          ),
                      ],
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}
