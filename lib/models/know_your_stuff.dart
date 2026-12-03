/// Shared data + a tiny text parser for the "Know Your Stuff" reference
/// section under Readings (prayers worth knowing, a tour of the church,
/// Mass etiquette). See `know_your_stuff_screen.dart` for the screen that
/// renders this (and its live fallback when nothing's been seeded yet)
/// and `services/know_your_stuff_service.dart` for the Firestore CRUD
/// that makes it admin-editable. Kept free of any Flutter import on
/// purpose - this is just data and plain-Dart text parsing, shared by
/// both the screen (rendering) and the service (seeding Firestore's
/// first content), same reasoning as the other files under `models/`.
///
/// Added 2026-12-03 at the project owner's own request, after the
/// screen first shipped as hardcoded content: "Please make know your
/// stuff editable by admin, Remember these can be added."
library;

/// One parsed line out of a section's free-text `body` field. Three
/// kinds: a sub-heading ("## " prefix), a paragraph (any other
/// non-"- "-prefixed line), or a bullet list (one or more consecutive
/// "- "-prefixed lines, grouped together). The admin editor's own field
/// hint spells out this same convention for whoever is typing content
/// in, so no separate documentation page is needed for it.
enum KnowYourStuffBlockType { heading, paragraph, bullets }

class KnowYourStuffBlock {
  final KnowYourStuffBlockType type;
  final String? text; // set for heading / paragraph
  final List<String>? bullets; // set for bullets

  const KnowYourStuffBlock._(this.type, this.text, this.bullets);
  const KnowYourStuffBlock.heading(String text) : this._(KnowYourStuffBlockType.heading, text, null);
  const KnowYourStuffBlock.paragraph(String text) : this._(KnowYourStuffBlockType.paragraph, text, null);
  const KnowYourStuffBlock.bullets(List<String> bullets) : this._(KnowYourStuffBlockType.bullets, null, bullets);
}

List<KnowYourStuffBlock> parseKnowYourStuffBody(String body) {
  final blocks = <KnowYourStuffBlock>[];
  var bulletBuffer = <String>[];
  void flushBullets() {
    if (bulletBuffer.isNotEmpty) {
      blocks.add(KnowYourStuffBlock.bullets(List.of(bulletBuffer)));
      bulletBuffer = [];
    }
  }

  for (final rawLine in body.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) {
      flushBullets();
      continue;
    }
    if (line.startsWith('## ')) {
      flushBullets();
      blocks.add(KnowYourStuffBlock.heading(line.substring(3).trim()));
    } else if (line.startsWith('- ')) {
      bulletBuffer.add(line.substring(2).trim());
    } else {
      flushBullets();
      blocks.add(KnowYourStuffBlock.paragraph(line));
    }
  }
  flushBullets();
  return blocks;
}

/// The exact content this screen shipped with on 2026-12-03, before it
/// became admin-editable (see PROJECT_STATUS.md for that story) - also
/// the fallback shown live whenever nothing has been seeded into
/// Firestore's `knowYourStuffSections` collection yet, so this screen can
/// never just go blank. `icon` is one of the keys
/// `know_your_stuff_screen.dart`'s own icon map understands; an
/// unrecognised key just falls back to a generic icon there, never a
/// crash. One deliberate wording change from the original source PDFs,
/// worth knowing about: the etiquette write-up named one specific parish
/// ("Our Lady of Fatima Church") - generalised here to "your parish
/// church," since this app serves every parish nationally, not just the
/// one the original handout was written for.
const List<Map<String, String>> knowYourStuffDefaultSections = [
  {
    'icon': 'heart',
    'title': 'Basic Catholic Prayers',
    'subtitle': 'Worth learning by heart',
    'body': '''
## The Sign of the Cross
In the name of the Father, the Son, and the Holy Spirit. Amen.

## Grace Before Meals
Bless us, O Lord, and these, Thy gifts, which we are about to receive from Thy bounty, through Christ, our Lord. Amen.

## Our Father (The Lord's Prayer)
Our Father, who art in heaven, hallowed be Thy Name. Thy Kingdom come, Thy Will be done, on Earth as it is in Heaven. Give us this day our daily bread, and forgive us our trespasses, as we forgive those who trespass against us, and lead us not into temptation, but deliver us from evil. Amen.

## Hail Mary
Hail Mary, full of grace; the Lord is with thee. Blessed art thou among women, and blessed is the fruit of thy womb, Jesus. Holy Mary, Mother of God, pray for us sinners, now and at the hour of our death. Amen.

## Glory Be
Glory be to the Father, and to the Son, and to the Holy Spirit. As it was in the beginning, is now, and ever shall be, world without end. Amen.

## Guardian Angel
Angel of God, my Guardian dear, to whom God's love commits me here, ever this day be at my side - to light and guard, to rule and guide. Amen.

## Prayer for All the Faithful Departed
Eternal rest grant unto them, O Lord, and let perpetual light shine upon them. May their souls and the souls of all the faithful departed, through the mercy of God, rest in peace. Amen.
''',
  },
  {
    'icon': 'church',
    'title': 'Tour of the Church',
    'subtitle': 'What things mean, and how to use them',
    'body': '''
## The Sign of the Cross
God's love for us: the Father sent His Son, Jesus, to die on the Cross for you so that your sins could be forgiven, and you could become an adopted child of God. Making the Sign of the Cross on yourself and praying in the name of the Father, the Son and the Holy Spirit will remind you of God's incredible love for you and each person.

How do we make it? We touch our forehead with our right hand and say, "In the name of the Father," then move down to the middle of our chest, saying "and of the Son," and our left then right shoulder stating, "and of the Holy Spirit, Amen."

- To pray it more reverently, being aware that you are addressing the Father, the Son, Jesus, and the Holy Spirit.
- To recognise the gesture you are making is a Cross, because Jesus died on the Cross for your sins.
- To become more and more aware of how much God loves you.
- To always keep in mind that God is Father, Son and Holy Spirit.

It is a prayer, not just an introduction - each time we make it and pray the words, we give praise to the three Persons of the Blessed Trinity. "Amen" at the end means "So be it" - it signifies that we believe the words we are praying. It is very important to know that this prayer is not complete when leaving out the words "In the name."

## Holy Water Etiquette
- Most Catholics enter their church, dip the finger(s) of their right hand in the font with holy water, and make the Sign of the Cross - and repeat this on leaving.
- The water is holy only insofar as it has been blessed by a priest. It is not magic - its power depends on the prayers, faith and devotion of the person who uses it.
- Holy water is used for baptisms, blessing persons, places and objects, and as protection against evil and danger.
- Traditionally, Catholics also keep holy water at home - in a font at the front or back door, or at bedroom doors - to bless themselves and their children (e.g. tucking them in at night).
- Holy water is a sacrament and should not be poured down the drain or sewer. If it's too old to use, pour it out on the ground.

## Proper Genuflecting (Kneeling)
- Genuflection is kneeling on one knee only, to acknowledge God's presence - the right knee brought completely to the floor as an outward sign of adoration.
- We genuflect to show honour to Jesus Christ present in the Blessed Sacrament (in the tabernacle, or exposed in the monstrance during Adoration).
- Genuflect toward the tabernacle on the right knee whenever entering or leaving a pew, except during Communion.
- Bowing is different from genuflecting - it communicates respect, reverence and gratitude.
- Genuflect when passing the tabernacle - look out for it, since it may not be visible (a side chapel, or even empty). If you don't walk by a tabernacle, a simple bow to the altar is appropriate instead.
- On Good Friday, when the Blessed Sacrament has been moved to the altar of repose, we do not genuflect before the empty tabernacle - look for the lamp kept burning near the tabernacle when the Blessed Sacrament is present.
- A less universal custom: genuflecting on two knees when the Blessed Sacrament is exposed in a gold monstrance for public adoration - optional, recognising Jesus is no longer behind a door.
- Also customary during the Creed on the Annunciation and Christmas, at the words "and by the Holy Spirit was incarnate of the Virgin Mary and became man" - a reminder of the reality of the Incarnation.

## The Confessional
- A special small room where the Sacrament of Reconciliation (also called Penance or Confession) takes place.
- A red light, when lit, indicates a session is in progress.
- Inside, there are two sides split by a partition - one for the penitent (the person confessing) and one for the priest (the confessor).
- The penitent's side has a kneeler and a chair.
- A guide is usually posted to help with the format - the priest will also gladly assist.
- Your confession can be anonymous or face to face.
''',
  },
  {
    'icon': 'checklist',
    'title': 'Proper Etiquette in Church and at Holy Mass',
    'subtitle': 'How to carry yourself at Mass',
    'body': '''
When people are guests in someone's home, they practice their best manners. If they are a guest in the House of God, their manners might increase tenfold. Your parish church is a House of God - always be mindful of its sacredness and that of the Holy Mass and other liturgies celebrated there. During Mass, we are brought sacramentally to the Last Supper, to the Cross at Calvary and to the Empty Tomb, so our attitude and posture should be an expression of gratitude and reverence for what God has done for us in Christ Jesus.

## Preparation for Holy Mass
Take the time to prepare for Mass as part of observing the Lord's Day - plan ahead and organise your family. Attend to details such as proper attire, washing your hands, and using the restroom at home rather than at church.

## Attire
The idea of "Sunday best" should be cultivated - dress modestly and err on the side of dressing up, not down; presume that most people will wear their best, most appropriate clothing, and do likewise.

## Arrival
Arrive a few minutes before Mass begins - this reduces distractions and gives time to get settled and focused. Sometimes things can't be helped, but chronic lateness is disruptive and disrespectful to God. Make sure all electronic devices are turned off before entering the church.

## Entering the Church
Bless yourself with holy water near the inner doors, thanking God for the graces received through Baptism as you do. When you reach your pew, genuflect toward the tabernacle to show respect for the Holy Eucharist reserved there (bending the right knee until it touches the floor; bowing instead is permissible only if a physical condition prevents genuflecting). Keep this etiquette even for a brief visit or private devotion, and genuflect whenever passing directly in front of the tabernacle.

## Quiet Time
Mass is not the time to socialise or talk with family or friends - kneel or sit quietly and pray instead, preparing yourself for the sacred mysteries about to be celebrated, and letting others do the same.

## Participation
Mass is the summit and source of the Church's life and the highest form of prayer we can offer God - all should listen attentively to the Word of God, respond fervently to the orations, and sing to the best of their ability. The Mass is the official prayer of the whole Church, not something individuals do their own way - no one, not even a priest, may add, remove or change anything in the liturgy on their own authority.

## Reception of the Holy Eucharist
Reserved for Catholics properly disposed and in a state of sanctifying grace - anyone conscious of grave (mortal) sin should go to Confession first. Abstain from food and drink (including gum and candy) for at least one hour beforehand, except water and medication.

The Eucharist may be received on the tongue or in the hand, always with reverence, bowing beforehand and responding "Amen" to "Body/Blood of Christ." On the hand: place one hand in the palm of the other, extend them visibly to the minister, then place the host in your mouth while still in the minister's presence. On the tongue: open your mouth wide. Never "self-communicate" or take the host from the minister's hand yourself - Communion is received, not taken, as a gift from the Lord. When receiving the Precious Blood, take the chalice in both hands, sip, and return it to the minister. Back at your pew, kneel and offer a prayer of thanksgiving - leaving immediately after Communion without praying is disrespectful to the Blessed Sacrament and can disrupt the congregation.

## Leaving the Church
Only leave once the priest has processed out. Genuflect toward the tabernacle when leaving the pew (in your pew, if the congregation is large, so as not to block the aisle), and keep a spirit of prayerful silence while exiting. Making the Sign of the Cross with holy water on the way out is customary, reminding us to live out our baptismal calling in the world. Anyone needing the sacristy should use the side doors, never passing through the sanctuary, which is a sacred place and not a thoroughfare.
''',
  },
];
