/// Short lines widely attributed to Greg Plitt in his motivational
/// videos and quote collections. Kept short so they fit a small card
/// and read well aloud. Generic sayings that circulate under his name
/// but belong to other people are deliberately left out.
const gregPlittQuotes = <String>[
  'Comfort is the enemy of achievement.',
  'The more you sweat in training, the less you bleed in battle.',
  'Second by second, you lose the opportunity to become the person you want to be. Take charge of your life.',
  'Every action has a purpose. When every action has a purpose, every action has a result.',
  'Opportunities don\'t come knocking on the door. They present themselves when you knock the door down.',
  'Today begins, tomorrow continues, and it never ends until you reach your goal.',
  'The real tragedy in life isn\'t someone who hasn\'t achieved their goal. It\'s the person that never had a goal to begin with.',
  'The mind always fails first, not the body. Make your mind work for you, not against you.',
  'It\'s early in the morning and your competition is still sleeping.',
  'The clock is ticking. Are you becoming the person you want to be?',
  'Make your dreams a reality, rep by rep.',
  'If you mentally believe it will happen, your body is going to find a way to make it physically happen.',
  'You are what you do repeatedly. Excellence is not an accident. It\'s a habit.',
  'If you don\'t want it bad enough, you\'ll find an excuse.',
  'Having the will to win is everything.',
  'Don\'t tell anyone you can\'t do something, because you can.',
  'Run your day. Stop letting it run you.',
  'Once you know where your current limits are, you know how to destroy them.',
  'The difference between a winner and a loser is that the winner gets back up and does it again.',
  'Life is a plan of action. If you don\'t have a plan, someone is going to use you as part of their plan.',
];

/// Preference keys, shared by the card, the rest timer and Settings.
const gregPlittQuotesKey = 'greg_plitt_quotes';
const gregPlittAutoSpeakKey = 'greg_plitt_auto_speak';

/// Deterministic daily pick, so Today and the rest timer agree and the
/// quote only changes with the date (or an explicit [offset] from the
/// "another one" button). [seed] lets the rest timer show a different
/// line from the Today card on the same day.
String gregPlittQuoteFor(DateTime day, {int offset = 0, int seed = 0}) {
  final dayNumber = DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).difference(DateTime.utc(2026)).inDays;
  final index = (dayNumber + offset + seed) % gregPlittQuotes.length;
  return gregPlittQuotes[index < 0 ? index + gregPlittQuotes.length : index];
}
