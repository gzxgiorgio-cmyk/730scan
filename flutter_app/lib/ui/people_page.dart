import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/store.dart';
import 'format.dart';

/// Persone note (te e i familiari): servono a riconoscere il codice fiscale sui documenti
/// anche quando l'OCR ne sbaglia qualche carattere.
class PeoplePage extends StatefulWidget {
  final Store store;
  const PeoplePage({super.key, required this.store});

  @override
  State<PeoplePage> createState() => _PeoplePageState();
}

class _PeoplePageState extends State<PeoplePage> {
  late final List<(TextEditingController, TextEditingController)> rows = [
    for (final p in widget.store.people) (TextEditingController(text: p.name), TextEditingController(text: p.cf)),
  ];
  String? error;

  @override
  void dispose() {
    for (final (a, b) in rows) {
      a.dispose();
      b.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final list = <Person>[];
    for (final (n, c) in rows) {
      final name = n.text.trim(), cf = cfNormalize(c.text);
      if (name.isEmpty && cf.isEmpty) continue;
      if (!isCfValid(cf)) {
        setState(() => error = 'Il codice fiscale di ${name.isEmpty ? 'una persona' : name} non è valido.');
        return;
      }
      list.add(Person(name.isEmpty ? cf : name, cf));
    }
    await widget.store.setPeople(list);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Persone')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            const Text('Con le persone note l’app riconosce il codice fiscale anche quando la foto non è perfetta.'),
            const SizedBox(height: 16),
            for (var i = 0; i < rows.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(children: [
                  Expanded(
                      child: TextField(controller: rows[i].$1, decoration: const InputDecoration(labelText: 'Nome'))),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: rows[i].$2,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(labelText: 'Codice fiscale'),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Togli',
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => rows.removeAt(i)),
                  ),
                ]),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => rows.add((TextEditingController(), TextEditingController()))),
                icon: const Icon(Icons.person_add_alt),
                label: const Text('Aggiungi persona'),
              ),
            ),
            if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: 16),
            FilledButton(onPressed: _save, child: const Text('Salva')),
          ]),
        ),
      ),
    );
  }
}
