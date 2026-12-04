import 'package:flutter/material.dart';

import '../data/store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Altro: aspetto dell'app e informazioni sull'archivio.
class MoreView extends StatelessWidget {
  final Store store;
  const MoreView({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return ListView(padding: const EdgeInsets.all(12), children: [
      CardBox(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Aspetto',
              style: TextStyle(fontFamily: fontHead, fontSize: 22, fontWeight: FontWeight.w600, color: p.ink)),
          const SizedBox(height: 10),
          PickChips<String>(
            items: const [('auto', 'Come il sistema'), ('light', 'Chiaro'), ('dark', 'Scuro')],
            selected: store.look,
            onPick: store.setLook,
          ),
        ]),
      ),
      const SizedBox(height: 12),
      CardBox(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Archivio',
              style: TextStyle(fontFamily: fontHead, fontSize: 22, fontWeight: FontWeight.w600, color: p.ink)),
          const SizedBox(height: 6),
          Text(
              '${store.expenses.length} documenti e ${store.people.length} persone, salvati solo su questo dispositivo.',
              style: TextStyle(color: p.muted)),
          const SizedBox(height: 4),
          SelectableText(store.dir.path, style: TextStyle(fontFamily: fontMono, fontSize: 12, color: p.muted)),
        ]),
      ),
      const SizedBox(height: 12),
      const Notice(
          'In arrivo nei prossimi passi: calcolo del 730, backup compatibile con la web app, export PDF e CSV.'),
    ]);
  }
}
