/// The administrative unit — e.g. "St Jude Parish". Holds the priests and
/// admin assignments shared across every church building it serves.
/// A parish can have one church (most common) or several (e.g. St Jude
/// Parish serves Vredenburg, Laaiplek, Laingville, Langebaan, Saldanha).
class Parish {
  final String id;
  final String dioceseId;
  final String name; // "St Jude Parish"
  final String slug; // "st-jude-parish"
  final Map<String, bool> featureFlags; // finances, shop, comments, associations
  final String contactPhone; // parish-wide fallback if a church has none of its own
  final String contactEmail;
  final String description; // free-text "about this parish" blurb, shown on its detail screen
  final Map<String, String> socialLinks; // e.g. {"facebook": "...", "whatsapp": "...", "website": "https://..."}
  // Defaults to true so nothing already public vanishes just from this
  // field being added - same reasoning as Church.isActive. Turned off by
  // hand (Super Admin's parish list) for a parish that doesn't have real
  // data entered yet, so it doesn't show to the public - e.g. every
  // seeded/placeholder parish except the one(s) actually being worked on.
  final bool isActive;
  // 2026-12-23, project owner's own ask ("I want to be able add the
  // banner for the parish") - same pair, same meaning, as Church's own
  // photoUrl/photoOverlayOpacity (see that model's own doc comments):
  // an admin-uploaded header photo for this parish's own page, plus how
  // much it's darkened so white title text on top of it stays readable.
  // Nullable/defaulted the same way - most parishes won't have one set.
  final String? photoUrl;
  final double photoOverlayOpacity;
  // 2026-12-24, project owner's own ask ("Add a Image round for the
  // parish to country like the church to make it look the same... if
  // different to the banner") - a separate round icon, distinct from
  // photoUrl above (the banner). Nullable - round_entity_icon.dart falls
  // back to a crop of photoUrl, then a generic icon, when this is unset.
  final String? iconUrl;
  // 2026-12-25, project owner's own ask ("Do I have an option to hide
  // it?" re: the Christmas & New Year's Mass Times section on this
  // parish's own page) - that section otherwise has no admin control at
  // all (unlike Notices/Prayers/Courses/Gallery/Marketplace below it,
  // which already hide themselves automatically when empty - see
  // VariableSections). Defaults to false so nothing already visible
  // disappears just from this field being added.
  final bool hideChristmasSection;

  Parish({
    required this.id,
    required this.dioceseId,
    required this.name,
    required this.slug,
    this.featureFlags = const {
      'finances': false,
      'shop': false,
      'comments': true,
      'associations': true,
    },
    this.contactPhone = '',
    this.contactEmail = '',
    this.description = '',
    this.socialLinks = const {},
    this.isActive = true,
    this.photoUrl,
    this.photoOverlayOpacity = 0.35,
    this.iconUrl,
    this.hideChristmasSection = false,
  });

  factory Parish.fromFirestore(String id, Map<String, dynamic> data) {
    return Parish(
      id: id,
      dioceseId: data['dioceseId'] as String,
      name: data['name'] as String,
      slug: data['slug'] as String? ?? id,
      featureFlags: Map<String, bool>.from(
        data['featureFlags'] ??
            {
              'finances': false,
              'shop': false,
              'comments': true,
              'associations': true,
            },
      ),
      contactPhone: data['contactPhone'] as String? ?? '',
      contactEmail: data['contactEmail'] as String? ?? '',
      description: data['description'] as String? ?? '',
      socialLinks: Map<String, String>.from(data['socialLinks'] ?? {}),
      isActive: data['isActive'] as bool? ?? true,
      photoUrl: data['photoUrl'] as String?,
      photoOverlayOpacity: (data['photoOverlayOpacity'] as num?)?.toDouble() ?? 0.35,
      iconUrl: data['iconUrl'] as String?,
      hideChristmasSection: data['hideChristmasSection'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toFirestore() => {
        'dioceseId': dioceseId,
        'name': name,
        'slug': slug,
        'featureFlags': featureFlags,
        'contactPhone': contactPhone,
        'contactEmail': contactEmail,
        'description': description,
        'socialLinks': socialLinks,
        'isActive': isActive,
        'photoUrl': photoUrl,
        'photoOverlayOpacity': photoOverlayOpacity,
        'iconUrl': iconUrl,
        'hideChristmasSection': hideChristmasSection,
      };
}

/// A priest belongs to a Parish (not a single Church) since one priest
/// commonly serves several church buildings under the same parish.
class Priest {
  final String id;
  final String name;
  final String role; // "Parish Priest" | "Assistant Priest"
  final String? phone;
  final String? photoUrl;
  final String? notes; // e.g. "Resident at Langebaan"
  final DateTime activeFrom;
  final DateTime? activeTo; // null = currently serving

  Priest({
    required this.id,
    required this.name,
    required this.role,
    this.phone,
    this.photoUrl,
    this.notes,
    required this.activeFrom,
    this.activeTo,
  });

  bool get isCurrent => activeTo == null;
}
