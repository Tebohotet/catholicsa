import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Reference/catechesis content for new and returning Catholics - prayers
/// worth knowing by heart, what things in a church mean and how to use
/// them, and how to carry yourself at Mass. Content adapted from three
/// handouts the project owner was given by "The Rite of Christian
/// Initiation of Adults - West Coast" (an RCIA program), reached from a
/// "Know Your Stuff" banner on the Readings tab - the project owner's
/// own chosen placement, 2026-12-03.
///
/// Deliberately static (baked into the app, not Firestore-editable like
/// most other content here) - this is settled catechesis that doesn't
/// vary per-parish and doesn't change often, so the usual admin-edit
/// machinery (a Firestore doc, a super-admin editor screen) would be
/// overhead without real benefit. If that changes - a parish wants its
/// own version, or this needs updating without a code push - this would
/// need to move to Firestore like everything else; flagged in
/// PROJECT_STATUS.md, not built that way tonight.
///
/// One wording change from the original source, worth knowing about:
/// the etiquette handout's intro named one specific church ("Our Lady of
/// Fatima Church") as "a House of God" - generalised to "your parish
/// church" here, since this app serves every parish in the country, not
/// just the one the original handout was written for. Everything else
/// is unchanged from the source documents.
class KnowYourStuffScreen extends StatelessWidget {
  const KnowYourStuffScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              color: AppColors.stone,
              padding: const EdgeInsets.fromLTRB(4, 12, 16, 20),
              child: Row(
                children: [
                  IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context)),
                  const Text('Know Your Stuff', style: TextStyle(fontFamily: appSerif, fontSize: 22, color: Colors.white)),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: const [
                  Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: Text(
                      'A few of the basics every Catholic - new or lifelong - can find useful: prayers worth knowing by heart, '
                      'what things in church mean, and how to carry yourself at Mass. Tap a topic to open it.',
                      style: TextStyle(fontSize: 13, color: Colors.black54, height: 1.4),
                    ),
                  ),
                  _PrayersSection(),
                  SizedBox(height: 12),
                  _TourSection(),
                  SizedBox(height: 12),
                  _EtiquetteSection(),
                  SizedBox(height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Prayer {
  final String title;
  final String body;
  const _Prayer(this.title, this.body);
}

class _PrayersSection extends StatelessWidget {
  const _PrayersSection();

  static const _prayers = [
    _Prayer('The Sign of the Cross', 'In the name of the Father, the Son, and the Holy Spirit. Amen.'),
    _Prayer('Grace Before Meals',
        'Bless us, O Lord, and these, Thy gifts, which we are about to receive from Thy bounty, through Christ, our Lord. Amen.'),
    _Prayer("Our Father (The Lord's Prayer)",
        'Our Father, who art in heaven, hallowed be Thy Name. Thy Kingdom come, Thy Will be done, on Earth as it is in Heaven. '
        'Give us this day our daily bread, and forgive us our trespasses, as we forgive those who trespass against us, '
        'and lead us not into temptation, but deliver us from evil. Amen.'),
    _Prayer('Hail Mary',
        'Hail Mary, full of grace; the Lord is with thee. Blessed art thou among women, and blessed is the fruit of thy womb, Jesus. '
        'Holy Mary, Mother of God, pray for us sinners, now and at the hour of our death. Amen.'),
    _Prayer('Glory Be',
        'Glory be to the Father, and to the Son, and to the Holy Spirit. As it was in the beginning, is now, and ever shall be, '
        'world without end. Amen.'),
    _Prayer('Guardian Angel',
        "Angel of God, my Guardian dear, to whom God's love commits me here, ever this day be at my side - to light and guard, "
        'to rule and guide. Amen.'),
    _Prayer('Prayer for All the Faithful Departed',
        'Eternal rest grant unto them, O Lord, and let perpetual light shine upon them. May their souls and the souls of all the '
        'faithful departed, through the mercy of God, rest in peace. Amen.'),
  ];

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.favorite_border, color: AppColors.brass),
        title: const Text('Basic Catholic Prayers', style: TextStyle(fontFamily: appSerif, fontSize: 16, fontWeight: FontWeight.w600)),
        subtitle: const Text('Worth learning by heart', style: TextStyle(fontSize: 11.5, color: Colors.black54)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final p in _prayers)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                  const SizedBox(height: 4),
                  Text(p.body, style: const TextStyle(fontSize: 13, height: 1.5, fontStyle: FontStyle.italic)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Shared by both the Tour and Etiquette sections below - a bold
/// sub-heading, same look either way.
class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Text(text, style: const TextStyle(fontFamily: appSerif, fontSize: 14.5, fontWeight: FontWeight.w600, color: AppColors.stoneDark)),
    );
  }
}

class _Para extends StatelessWidget {
  final String text;
  const _Para(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text, style: const TextStyle(fontSize: 13, height: 1.5)),
    );
  }
}

class _Bullets extends StatelessWidget {
  final List<String> points;
  const _Bullets(this.points);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final p in points)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('•  ', style: TextStyle(fontSize: 13)),
                Expanded(child: Text(p, style: const TextStyle(fontSize: 13, height: 1.45))),
              ],
            ),
          ),
      ],
    );
  }
}

class _TourSection extends StatelessWidget {
  const _TourSection();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.church_outlined, color: AppColors.brass),
        title: const Text('Tour of the Church', style: TextStyle(fontFamily: appSerif, fontSize: 16, fontWeight: FontWeight.w600)),
        subtitle: const Text('What things mean, and how to use them', style: TextStyle(fontSize: 11.5, color: Colors.black54)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          _Heading('The Sign of the Cross'),
          _Para(
            "God's love for us: the Father sent His Son, Jesus, to die on the Cross for you so that your sins could be forgiven, "
            'and you could become an adopted child of God. Making the Sign of the Cross on yourself and praying in the name of '
            'the Father, the Son and the Holy Spirit will remind you of God\'s incredible love for you and each person.',
          ),
          _Para(
            'How do we make it? We touch our forehead with our right hand and say, "In the name of the Father," then move down '
            'to the middle of our chest, saying "and of the Son," and our left then right shoulder stating, "and of the Holy '
            'Spirit, Amen."',
          ),
          _Bullets([
            'To pray it more reverently, being aware that you are addressing the Father, the Son, Jesus, and the Holy Spirit.',
            'To recognise the gesture you are making is a Cross, because Jesus died on the Cross for your sins.',
            'To become more and more aware of how much God loves you.',
            'To always keep in mind that God is Father, Son and Holy Spirit.',
          ]),
          _Para(
            'It is a prayer, not just an introduction - each time we make it and pray the words, we give praise to the three '
            'Persons of the Blessed Trinity. "Amen" at the end means "So be it" - it signifies that we believe the words we are '
            'praying. It is very important to know that this prayer is not complete when leaving out the words "In the name."',
          ),
          _Heading('Holy Water Etiquette'),
          _Bullets([
            'Most Catholics enter their church, dip the finger(s) of their right hand in the font with holy water, and make the Sign of the Cross - and repeat this on leaving.',
            "The water is holy only insofar as it has been blessed by a priest. It is not magic - its power depends on the prayers, faith and devotion of the person who uses it.",
            'Holy water is used for baptisms, blessing persons, places and objects, and as protection against evil and danger.',
            'Traditionally, Catholics also keep holy water at home - in a font at the front or back door, or at bedroom doors - to bless themselves and their children (e.g. tucking them in at night).',
            "Holy water is a sacrament and should not be poured down the drain or sewer. If it's too old to use, pour it out on the ground.",
          ]),
          _Heading('Proper Genuflecting (Kneeling)'),
          _Bullets([
            'Genuflection is kneeling on one knee only, to acknowledge God\'s presence - the right knee brought completely to the floor as an outward sign of adoration.',
            'We genuflect to show honour to Jesus Christ present in the Blessed Sacrament (in the tabernacle, or exposed in the monstrance during Adoration).',
            'Genuflect toward the tabernacle on the right knee whenever entering or leaving a pew, except during Communion.',
            'Bowing is different from genuflecting - it communicates respect, reverence and gratitude.',
            'Genuflect when passing the tabernacle - look out for it, since it may not be visible (a side chapel, or even empty). If you don\'t walk by a tabernacle, a simple bow to the altar is appropriate instead.',
            'On Good Friday, when the Blessed Sacrament has been moved to the altar of repose, we do not genuflect before the empty tabernacle - look for the lamp kept burning near the tabernacle when the Blessed Sacrament is present.',
            'A less universal custom: genuflecting on two knees when the Blessed Sacrament is exposed in a gold monstrance for public adoration - optional, recognising Jesus is no longer behind a door.',
            'Also customary during the Creed on the Annunciation and Christmas, at the words "and by the Holy Spirit was incarnate of the Virgin Mary and became man" - a reminder of the reality of the Incarnation.',
          ]),
          _Heading('The Confessional'),
          _Bullets([
            'A special small room where the Sacrament of Reconciliation (also called Penance or Confession) takes place.',
            'A red light, when lit, indicates a session is in progress.',
            'Inside, there are two sides split by a partition - one for the penitent (the person confessing) and one for the priest (the confessor).',
            'The penitent\'s side has a kneeler and a chair.',
            'A guide is usually posted to help with the format - the priest will also gladly assist.',
            'Your confession can be anonymous or face to face.',
          ]),
        ],
      ),
    );
  }
}

class _EtiquetteSection extends StatelessWidget {
  const _EtiquetteSection();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.checklist_rtl, color: AppColors.brass),
        title: const Text('Proper Etiquette in Church and at Holy Mass',
            style: TextStyle(fontFamily: appSerif, fontSize: 16, fontWeight: FontWeight.w600)),
        subtitle: const Text('How to carry yourself at Mass', style: TextStyle(fontSize: 11.5, color: Colors.black54)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          _Para(
            'When people are guests in someone\'s home, they practice their best manners. If they are a guest in the House of '
            'God, their manners might increase tenfold. Your parish church is a House of God - always be mindful of its '
            'sacredness and that of the Holy Mass and other liturgies celebrated there. During Mass, we are brought '
            'sacramentally to the Last Supper, to the Cross at Calvary and to the Empty Tomb, so our attitude and posture '
            'should be an expression of gratitude and reverence for what God has done for us in Christ Jesus.',
          ),
          _Heading('Preparation for Holy Mass'),
          _Para(
            'Take the time to prepare for Mass as part of observing the Lord\'s Day - plan ahead and organise your family. '
            'Attend to details such as proper attire, washing your hands, and using the restroom at home rather than at church.',
          ),
          _Heading('Attire'),
          _Para(
            'The idea of "Sunday best" should be cultivated - dress modestly and err on the side of dressing up, not down; '
            'presume that most people will wear their best, most appropriate clothing, and do likewise.',
          ),
          _Heading('Arrival'),
          _Para(
            'Arrive a few minutes before Mass begins - this reduces distractions and gives time to get settled and focused. '
            'Sometimes things can\'t be helped, but chronic lateness is disruptive and disrespectful to God. Make sure all '
            'electronic devices are turned off before entering the church.',
          ),
          _Heading('Entering the Church'),
          _Para(
            'Bless yourself with holy water near the inner doors, thanking God for the graces received through Baptism as you '
            'do. When you reach your pew, genuflect toward the tabernacle to show respect for the Holy Eucharist reserved '
            'there (bending the right knee until it touches the floor; bowing instead is permissible only if a physical '
            'condition prevents genuflecting). Keep this etiquette even for a brief visit or private devotion, and genuflect '
            'whenever passing directly in front of the tabernacle.',
          ),
          _Heading('Quiet Time'),
          _Para(
            'Mass is not the time to socialise or talk with family or friends - kneel or sit quietly and pray instead, '
            'preparing yourself for the sacred mysteries about to be celebrated, and letting others do the same.',
          ),
          _Heading('Participation'),
          _Para(
            'Mass is the summit and source of the Church\'s life and the highest form of prayer we can offer God - all should '
            'listen attentively to the Word of God, respond fervently to the orations, and sing to the best of their ability. '
            'The Mass is the official prayer of the whole Church, not something individuals do their own way - no one, not '
            'even a priest, may add, remove or change anything in the liturgy on their own authority.',
          ),
          _Heading('Reception of the Holy Eucharist'),
          _Para(
            'Reserved for Catholics properly disposed and in a state of sanctifying grace - anyone conscious of grave (mortal) '
            'sin should go to Confession first. Abstain from food and drink (including gum and candy) for at least one hour '
            'beforehand, except water and medication.',
          ),
          _Para(
            'The Eucharist may be received on the tongue or in the hand, always with reverence, bowing beforehand and '
            'responding "Amen" to "Body/Blood of Christ." On the hand: place one hand in the palm of the other, extend them '
            'visibly to the minister, then place the host in your mouth while still in the minister\'s presence. On the '
            'tongue: open your mouth wide. Never "self-communicate" or take the host from the minister\'s hand yourself - '
            'Communion is received, not taken, as a gift from the Lord. When receiving the Precious Blood, take the chalice '
            'in both hands, sip, and return it to the minister. Back at your pew, kneel and offer a prayer of thanksgiving - '
            'leaving immediately after Communion without praying is disrespectful to the Blessed Sacrament and can disrupt '
            'the congregation.',
          ),
          _Heading('Leaving the Church'),
          _Para(
            'Only leave once the priest has processed out. Genuflect toward the tabernacle when leaving the pew (in your pew, '
            'if the congregation is large, so as not to block the aisle), and keep a spirit of prayerful silence while '
            'exiting. Making the Sign of the Cross with holy water on the way out is customary, reminding us to live out our '
            'baptismal calling in the world. Anyone needing the sacristy should use the side doors, never passing through the '
            'sanctuary, which is a sacred place and not a thoroughfare.',
          ),
        ],
      ),
    );
  }
}
