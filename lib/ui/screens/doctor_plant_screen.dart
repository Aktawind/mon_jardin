/*
* Docteur Plante : diagnostic par questions successives (arbre de décision
* en JSON). Peut être lancé pour une plante précise ; le diagnostic peut
* alors être noté dans son journal.
*/

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../../data/database_service.dart';
import '../../models/plant.dart';
import '../../models/plant_event.dart';
import '../../services/diagnostic_service.dart';
import '../../models/diagnostic_node.dart';
import '../common/main_drawer.dart';

class DoctorPlantScreen extends StatefulWidget {
  /// La plante examinée (lancé depuis sa fiche), ou null (menu principal).
  final Plant? plant;

  const DoctorPlantScreen({super.key, this.plant});

  @override
  State<DoctorPlantScreen> createState() => _DoctorPlantScreenState();
}

/// Une étape de la conversation : la question ou le diagnostic affiché, et
/// la réponse choisie ensuite (null tant qu'on n'a pas répondu).
class _Step {
  final String file;
  final DiagnosticNode node;
  String? answer;
  _Step(this.file, this.node);
}

class _DoctorPlantScreenState extends State<DoctorPlantScreen> {
  final DiagnosticService _service = DiagnosticService();
  final ScrollController _scrollController = ScrollController();

  final List<_Step> _steps = [];
  bool _loading = true;
  bool _saved = false;

  _Step? get _current => _steps.isEmpty ? null : _steps.last;

  @override
  void initState() {
    super.initState();
    _restart();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _restart() async {
    setState(() {
      _steps.clear();
      _loading = true;
      _saved = false;
    });
    final node = await _service.start();
    _show('root', node);
  }

  void _show(String file, DiagnosticNode? node) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (node != null) _steps.add(_Step(file, node));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _choose(DiagnosticChoice choice) async {
    final step = _current!;
    final file = choice.targetFile ?? step.file;
    setState(() {
      step.answer = choice.label;
      _loading = true;
    });
    await Future.delayed(const Duration(milliseconds: 400)); // Le docteur « réfléchit »
    final next = await _service.navigate(file, choice.targetNode);
    _show(file, next);
  }

  /// Revient à la question précédente (annule la dernière réponse).
  void _back() {
    if (_steps.length < 2) return;
    setState(() {
      _steps.removeLast();
      _steps.last.answer = null;
      _saved = false;
    });
  }

  Future<void> _saveToJournal() async {
    final node = _current!.node;
    var plant = widget.plant;
    if (plant == null) {
      final plants = await DatabaseService().getPlants();
      if (!mounted) return;
      plant = await showModalBottomSheet<Plant>(
        context: context,
        builder: (ctx) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(
                title: Text("Quelle plante ?", style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              for (final p in plants)
                ListTile(
                  leading: const Icon(Icons.spa),
                  title: Text(p.displayName),
                  subtitle: Text(p.species),
                  onTap: () => Navigator.pop(ctx, p),
                ),
            ],
          ),
        ),
      );
    }
    if (plant == null) return;
    await DatabaseService().logEvent(
      PlantEvent(plantId: plant.id, type: 'diagnosis', date: DateTime.now(), note: "${node.title}\n${node.advice}"),
    );
    if (!mounted) return;
    setState(() => _saved = true);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text("Diagnostic noté dans le journal de ${plant.displayName}.")));
  }

  @override
  Widget build(BuildContext context) {
    final current = _current;
    final messages = <Widget>[
      if (widget.plant != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Center(
            child: Chip(
              avatar: const Icon(Icons.spa, size: 18),
              label: Text("Consultation pour ${widget.plant!.displayName}"),
            ),
          ),
        ),
      for (final step in _steps) ...[
        _DoctorBubble(node: step.node),
        if (step.answer != null) _UserBubble(text: step.answer!),
      ],
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text("Dr. Chlorofeel 🌱"),
        backgroundColor: context.barBg,
        foregroundColor: context.onBar,
        actions: [IconButton(icon: const Icon(Icons.refresh), tooltip: "Recommencer", onPressed: _restart)],
      ),
      drawer: widget.plant == null ? const MainDrawer(currentIndex: 4) : null,
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: messages.length + (_loading ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == messages.length) {
                  return const Padding(
                    padding: EdgeInsets.all(8.0),
                    child: Align(alignment: Alignment.centerLeft, child: CircularProgressIndicator(strokeWidth: 2)),
                  );
                }
                return messages[index];
              },
            ),
          ),

          // RÉPONSES POSSIBLES
          if (!_loading && current != null && !current.node.isSolution)
            Container(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.45),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: BoxDecoration(color: context.subtle),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_steps.length > 1)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _back,
                        icon: const Icon(Icons.undo),
                        label: const Text("Revenir à la question précédente"),
                      ),
                    ),
                  Flexible(
                    child: Scrollbar(
                      thumbVisibility: true,
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          ...current.node.choices!.map(
                            (choice) => Padding(
                              padding: const EdgeInsets.only(bottom: 8.0),
                              child: ElevatedButton(
                                onPressed: () => _choose(choice),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: context.colors.surface,
                                  foregroundColor: Theme.of(context).colorScheme.primary,
                                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                                  side: BorderSide(color: Theme.of(context).colorScheme.primary),
                                ),
                                child: Text(choice.label, textAlign: TextAlign.center),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // FIN DU DIAGNOSTIC
          if (!_loading && current != null && current.node.isSolution)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(onPressed: _back, icon: const Icon(Icons.undo), label: const Text("Revenir")),
                    OutlinedButton.icon(
                      onPressed: _saved ? null : _saveToJournal,
                      icon: Icon(_saved ? Icons.check : Icons.history_edu),
                      label: Text(_saved ? "Noté dans le journal" : "Noter dans le journal"),
                    ),
                    ElevatedButton.icon(
                      onPressed: _restart,
                      icon: const Icon(Icons.refresh),
                      label: const Text("Nouveau diagnostic"),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// --- BULLES DE CHAT ---

class _DoctorBubble extends StatelessWidget {
  final DiagnosticNode node;

  const _DoctorBubble({required this.node});

  @override
  Widget build(BuildContext context) {
    Color bubbleColor = context.tintLight(Colors.teal);
    Color textColor = context.colors.onSurface;
    String? gravity;

    if (node.isSolution) {
      switch (node.severity) {
        case 'high':
          bubbleColor = context.tintLight(Colors.red);
          textColor = context.onTint(Colors.red);
          gravity = "À traiter vite";
        case 'medium':
          bubbleColor = context.tintLight(Colors.orange);
          textColor = context.onTint(Colors.orange);
          gravity = "À surveiller";
        default:
          bubbleColor = context.tintLight(Colors.green);
          textColor = context.onTint(Colors.green);
          gravity = "Pas grave";
      }
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(16),
        constraints: BoxConstraints(maxWidth: node.isSolution ? 520 : 360),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: const BorderRadius.only(
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(16),
            bottomRight: Radius.circular(16),
          ),
          border: node.isSolution ? Border.all(color: textColor.withValues(alpha: 0.3)) : null,
        ),
        child: node.isSolution
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.medical_services, size: 16, color: textColor),
                      const SizedBox(width: 8),
                      Text(
                        "Diagnostic · $gravity",
                        style: TextStyle(fontWeight: FontWeight.bold, color: textColor),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    node.title ?? '',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: textColor),
                  ),
                  const SizedBox(height: 6),
                  Text(node.description ?? '', style: TextStyle(color: textColor)),
                  const SizedBox(height: 12),
                  Text(
                    "💡 Que faire",
                    style: TextStyle(fontWeight: FontWeight.bold, color: textColor),
                  ),
                  const SizedBox(height: 4),
                  Text(node.advice ?? '', style: TextStyle(color: textColor)),
                ],
              )
            : Text(node.question ?? '', style: TextStyle(color: textColor)),
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  final String text;

  const _UserBubble({required this.text});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(maxWidth: 280),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            bottomLeft: Radius.circular(16),
            bottomRight: Radius.circular(16),
          ),
        ),
        child: Text(text, style: const TextStyle(color: Colors.white)),
      ),
    );
  }
}
