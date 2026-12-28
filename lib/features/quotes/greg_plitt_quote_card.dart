import 'package:material_ui/material_ui.dart';

import '../../core/forge_components.dart' show tr;
import '../../infrastructure/forge_database.dart';
import 'greg_plitt_quotes.dart';
import 'quote_speaker.dart';

bool gregPlittQuotesOn(ForgeDatabase db) =>
    db.preference(gregPlittQuotesKey) != 'false';

bool gregPlittAutoSpeakOn(ForgeDatabase db) =>
    db.preference(gregPlittAutoSpeakKey) == 'true';

/// Guards auto-speak on the Today card to once per app launch, so
/// returning to the tab doesn't read the quote again.
bool _autoSpokeThisLaunch = false;

/// Small Greg Plitt quote card for the Today page. Tap the speaker (or
/// the card) to hear it; the refresh button shows another line. Hidden
/// entirely when the setting is off.
class GregPlittQuoteCard extends StatefulWidget {
  const GregPlittQuoteCard({super.key, required this.database, this.speaker});

  final ForgeDatabase database;

  /// Injectable for tests.
  final QuoteSpeaker? speaker;

  @override
  State<GregPlittQuoteCard> createState() => _GregPlittQuoteCardState();
}

class _GregPlittQuoteCardState extends State<GregPlittQuoteCard> {
  int offset = 0;

  QuoteSpeaker get speaker => widget.speaker ?? sharedQuoteSpeaker;
  String get quote => gregPlittQuoteFor(DateTime.now(), offset: offset);

  @override
  void initState() {
    super.initState();
    if (gregPlittQuotesOn(widget.database) &&
        gregPlittAutoSpeakOn(widget.database) &&
        !_autoSpokeThisLaunch) {
      _autoSpokeThisLaunch = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) speaker.speak(quote);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!gregPlittQuotesOn(widget.database)) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: colors.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          onTap: () => speaker.speak(quote),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.format_quote_rounded,
                  size: 20,
                  color: colors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        quote,
                        style: const TextStyle(
                          fontSize: 15.5,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '— Greg Plitt',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: const ValueKey('greg_plitt_speak'),
                  tooltip: tr(context, 'Read aloud', '朗讀'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.volume_up_outlined, size: 20),
                  onPressed: () => speaker.speak(quote),
                ),
                IconButton(
                  key: const ValueKey('greg_plitt_next'),
                  tooltip: tr(context, 'Another quote', '換一句'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                  onPressed: () => setState(() => offset++),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One-line version for the expanded rest timer: quote, attribution and
/// a speaker button, nothing that gets in the way of the controls.
class GregPlittQuoteLine extends StatelessWidget {
  const GregPlittQuoteLine({super.key, required this.database, this.speaker});

  final ForgeDatabase database;
  final QuoteSpeaker? speaker;

  @override
  Widget build(BuildContext context) {
    if (!gregPlittQuotesOn(database)) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    // Seed 7 so resting shows a different line from the Today card.
    final quote = gregPlittQuoteFor(DateTime.now(), seed: 7);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.format_quote_rounded, size: 16, color: colors.primary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '$quote — Greg Plitt',
            style: TextStyle(
              fontSize: 13,
              height: 1.35,
              color: colors.onSurface,
            ),
          ),
        ),
        IconButton(
          key: const ValueKey('greg_plitt_rest_speak'),
          tooltip: tr(context, 'Read aloud', '朗讀'),
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          icon: const Icon(Icons.volume_up_outlined, size: 18),
          onPressed: () => (speaker ?? sharedQuoteSpeaker).speak(quote),
        ),
      ],
    );
  }
}
