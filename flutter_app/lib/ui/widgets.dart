import 'dart:io';

import 'package:flutter/material.dart';

import 'format.dart';
import 'theme.dart';

/// Importo con il carattere da cassa della web app.
class Money extends StatelessWidget {
  final double value;
  final double size;
  final Color? color;
  final FontWeight weight;
  final String suffix;
  const Money(this.value, {super.key, this.size = 15, this.color, this.weight = FontWeight.w600, this.suffix = ''});

  @override
  Widget build(BuildContext context) {
    final reg = context.pal.registro;
    return Text(
      '${euro(value)}$suffix',
      style: TextStyle(
          fontFamily: reg && size >= 20 ? fontHead : fontMono,
          fontSize: size,
          fontWeight: reg && size >= 20 ? FontWeight.w700 : weight,
          fontFeatures: const [FontFeature.tabularFigures()],
          color: color ?? context.pal.ink),
    );
  }
}

/// Etichetta piccola in maiuscolo spaziato (come "ANNO DI COMPETENZA" nella web app).
class Kicker extends StatelessWidget {
  final String text;
  final Color? color;
  const Kicker(this.text, {super.key, this.color});

  @override
  Widget build(BuildContext context) => context.pal.registro
      ? Text(text,
          style: TextStyle(
              fontFamily: fontBody, fontSize: 12, color: color ?? context.pal.muted, fontWeight: FontWeight.w600))
      : Text(
          text.toUpperCase(),
          style: TextStyle(
              fontFamily: fontMono,
              fontSize: 11,
              letterSpacing: 1.1,
              color: color ?? context.pal.muted,
              fontWeight: FontWeight.w500),
        );
}

enum TagKind { cat, person, none, ded, warn }

/// Etichetta a pillola per rigo del 730 e persona.
class Tag extends StatelessWidget {
  final String text;
  final TagKind kind;
  const Tag(this.text, {super.key, this.kind = TagKind.cat});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = switch (kind) {
      TagKind.none => p.bad,
      TagKind.ded => p.ded,
      TagKind.warn => p.accent,
      _ => p.primary,
    };
    if (p.registro) {
      // chip pieno e squadrato; le persone in grigio, per distinguerle dal rigo del 730
      final person = kind == TagKind.person;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: person ? p.raise : Color.lerp(p.surface, c, 0.12),
          borderRadius: BorderRadius.circular(p.rChip),
        ),
        child: Text(text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 12,
                fontWeight: person ? FontWeight.w500 : FontWeight.w600,
                color: person ? Color.lerp(p.ink, p.muted, 0.5) : Color.lerp(c, p.ink, 0.15))),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Color.lerp(c, p.surface, 0.45)!),
      ),
      child: Text(text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color.lerp(c, p.ink, 0.15))),
    );
  }
}

/// Carta bianca a bordi arrotondati.
class CardBox extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  const CardBox({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.color});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: Material(
          color: color ?? context.pal.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(context.pal.rCard),
            side: BorderSide(color: context.pal.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(padding: padding, child: child),
        ),
      );
}

/// Il riepilogo a forma di scontrino, col bordo inferiore strappato.
class Paper extends StatelessWidget {
  final Widget child;
  const Paper({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (p.registro) {
      // riepilogo a tinta piena: dentro, i colori diventano quelli "sopra il colore principale"
      final on = p.onSolid();
      final theme = Theme.of(context);
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(p.rCard)),
        child: Theme(
          data: theme.copyWith(extensions: [on]),
          child: IconTheme.merge(
            data: IconThemeData(color: on.ink),
            child: DefaultTextStyle.merge(style: TextStyle(color: on.ink), child: child),
          ),
        ),
      );
    }
    return ClipPath(
      clipper: _TornEdge(),
      child: Container(
        color: p.raise,
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 22),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: p.tint, borderRadius: BorderRadius.circular(10)),
          child: child,
        ),
      ),
    );
  }
}

class _TornEdge extends CustomClipper<Path> {
  @override
  Path getClip(Size s) {
    const t = 8.0, h = 6.0;
    final path = Path()
      ..lineTo(s.width, 0)
      ..lineTo(s.width, s.height - h);
    var x = s.width;
    var up = false;
    while (x > 0) {
      x -= t / 2;
      path.lineTo(x < 0 ? 0 : x, up ? s.height - h : s.height);
      up = !up;
    }
    return path..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Riga etichetta / importo dei riepiloghi.
class SumLine extends StatelessWidget {
  final String label;
  final double value;
  final Color? color;
  final bool strong;
  final String? count;
  const SumLine(this.label, this.value, {super.key, this.color, this.strong = false, this.count});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: label),
                  if (count != null) TextSpan(text: ' ($count)', style: TextStyle(color: context.pal.muted)),
                ]),
                style: TextStyle(fontSize: 14, color: color ?? context.pal.ink)),
          ),
          const SizedBox(width: 12),
          Money(value, size: 14, color: color, weight: strong ? FontWeight.w600 : FontWeight.w500),
        ]),
      );
}

/// Spiegazioni in parole semplici dei termini del 730 (si aprono toccando la «i» accanto all'etichetta).
const glossary = <String, String>{
  'Rigo del 730': 'La riga del quadro E del modello 730 in cui va la spesa. Decide quanto vale lo sconto: per esempio '
      'le spese sanitarie (E1) danno il 19% di quello che supera i primi 129,11 euro dell’anno.',
  'Anno di competenza': 'L’anno in cui hai pagato la spesa. Va nella dichiarazione dell’anno dopo: una spesa pagata '
      'nel 2026 va nel 730 del 2027.',
  'Importo ammesso': 'La parte del documento che conta per lo sconto. Di solito è il totale; è meno quando una parte '
      'non è detraibile, per esempio un prodotto non sanitario nello scontrino o la quota pagata dall’assicurazione.',
  'Rimborso mutua o fondo': 'Quanto ti hanno restituito una mutua, un’assicurazione o il fondo sanitario aziendale. '
      'Quella parte non è detraibile e viene tolta.',
  'Pagato con': 'Per quasi tutte le detrazioni al 19% serve pagare con carta, bancomat o bonifico. In contanti vanno '
      'bene solo farmaci, dispositivi medici e prestazioni di strutture pubbliche o convenzionate con il Servizio '
      'sanitario. Conserva la ricevuta del POS o del bonifico.',
  'Persona': 'Chi ha sostenuto la spesa o per chi è stata fatta: il codice fiscale scritto sullo scontrino o sulla '
      'fattura. Le spese dei familiari a carico vanno nella dichiarazione di chi li ha a carico.',
  'Redditi e ritenute': 'Il reddito di ogni quadro del 730 (A terreni, B fabbricati, C lavoro e pensione, D altri '
      'redditi) e le ritenute IRPEF già trattenute. La CU è il riepilogo annuale che ricevi dal datore di lavoro o '
      'dall’INPS: la trovi nel portale del datore di lavoro, su MyINPS o nel 730 precompilato dell’Agenzia delle Entrate.',
};

/// Apre la spiegazione di un termine del 730.
void showTerm(BuildContext context, String term) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(term, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(glossary[term] ?? '', style: const TextStyle(fontSize: 15, height: 1.4)),
          ]),
        ),
      ),
    );

/// «i» toccabile che spiega un termine.
class TermInfo extends StatelessWidget {
  final String term;
  const TermInfo(this.term, {super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Che cos’è: $term',
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => showTerm(context, term),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Icon(Icons.info_outline, size: 16, color: context.pal.muted),
          ),
        ),
      );
}

/// Etichetta sopra un campo, come nei moduli della web app; con la «i» se il termine ha una spiegazione.
class FieldLabel extends StatelessWidget {
  final String text;
  const FieldLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final label = Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.pal.ink));
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: glossary.containsKey(text)
          ? Row(children: [Flexible(child: label), const SizedBox(width: 2), TermInfo(text)])
          : label,
    );
  }
}

/// Scelta con un tocco tra poche alternative (persona, rigo del 730).
class PickChips<T> extends StatelessWidget {
  final List<(T, String)> items;
  final T? selected;
  final ValueChanged<T> onPick;
  final Widget? trailing;
  const PickChips({super.key, required this.items, required this.selected, required this.onPick, this.trailing});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Wrap(spacing: 6, runSpacing: 6, children: [
      for (final (v, label) in items)
        InkWell(
          borderRadius: BorderRadius.circular(p.registro ? 10 : 20),
          onTap: () => onPick(v),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: v == selected ? p.primary : p.surface,
              borderRadius: BorderRadius.circular(p.registro ? 10 : 20),
              border: Border.all(color: v == selected ? p.primary : p.line),
            ),
            child: Text(label,
                style:
                    TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: v == selected ? p.onPrimary : p.ink)),
          ),
        ),
      if (trailing != null) trailing!,
    ]);
  }
}

/// Miniatura della foto (o segnaposto).
class DocThumb extends StatelessWidget {
  final String? path;
  final double w, h;
  const DocThumb(this.path, {super.key, this.w = 46, this.h = 58});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final f = path;
    final has = f != null && File(f).existsSync();
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: w,
        height: h,
        decoration: BoxDecoration(color: p.raise, border: Border.all(color: p.line)),
        child: has
            ? Image.file(File(f), fit: BoxFit.cover, cacheWidth: 160)
            : Icon(Icons.receipt_long_outlined, size: 20, color: p.muted),
      ),
    );
  }
}

/// Riquadro di avviso giallo (come "L'OCR sbaglia…").
class Notice extends StatelessWidget {
  final String text;
  final bool bad;
  const Notice(this.text, {super.key, this.bad = false});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bad ? p.badBg : p.warnBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: (bad ? p.bad : p.accent).withValues(alpha: 0.45)),
      ),
      child: Text(text, style: TextStyle(fontSize: 13.5, color: bad ? p.bad : p.ink)),
    );
  }
}

/// Codice fiscale su una riga sola: se non ci sta, il testo si rimpicciolisce invece di andare a capo.
class CfText extends StatelessWidget {
  final String cf;
  final TextStyle? style;
  const CfText(this.cf, {super.key, this.style});

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child:
            Text(cf, maxLines: 1, softWrap: false, style: (style ?? const TextStyle()).copyWith(fontFamily: fontMono)),
      );
}
