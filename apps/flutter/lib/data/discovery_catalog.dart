import 'package:flutter/material.dart';

/// Une saga / un univers (Star Wars, Marvel, Game of Thrones...).
class SagaDef {
  final String name;
  final bool isTv;

  /// Nom de la collection TMDB (films).
  final String? collectionQuery;

  /// Ou : tous les films / séries d'un studio (ex. Marvel Studios).
  final String? companyQuery;

  /// Ou : liste de titres (surtout pour les séries).
  final List<String> titles;

  final Color color;

  const SagaDef(
    this.name, {
    this.isTv = false,
    this.collectionQuery,
    this.companyQuery,
    this.titles = const [],
    this.color = const Color(0xFF1E3A5F),
  });
}

/// Studio (films) ou chaîne / plateforme (séries).
class StudioDef {
  final String name;
  final bool isTv;
  final String? companyQuery; // films : recherche par nom
  final int? networkId; // séries : identifiant TMDB de la chaîne

  /// Couleur de fond de la tuile (couleur de la marque).
  final Color color;

  /// Couleur appliquée au logo (blanc en général) ; null = couleurs d'origine.
  final Color? tint;

  const StudioDef(
    this.name, {
    this.isTv = false,
    this.companyQuery,
    this.networkId,
    this.color = const Color(0xFF1A1A1A),
    this.tint = Colors.white,
  });
}

/// Palmarès d'une récompense.
class AwardDef {
  final String name;
  final String subtitle;
  final bool isTv;
  final List<(String, int)> winners; // (titre original, année)
  final Color color;
  const AwardDef(
    this.name,
    this.subtitle, {
    required this.winners,
    this.isTv = false,
    this.color = const Color(0xFF8A6D1D),
  });
}

class DiscoveryCatalog {
  DiscoveryCatalog._();

  static const movieSagas = <SagaDef>[
    SagaDef('Star Wars', collectionQuery: 'Star Wars Collection', color: Color(0xFF111111)),
    SagaDef('Marvel', companyQuery: 'Marvel Studios', color: Color(0xFFB71C1C)),
    SagaDef('Harry Potter', collectionQuery: 'Harry Potter Collection', color: Color(0xFF4A3B1F)),
    SagaDef('Le Seigneur des anneaux', collectionQuery: 'The Lord of the Rings Collection', color: Color(0xFF5D4A1F)),
    SagaDef('Le Hobbit', collectionQuery: 'The Hobbit Collection', color: Color(0xFF3E5A2B)),
    SagaDef('James Bond', collectionQuery: 'James Bond Collection', color: Color(0xFF263238)),
    SagaDef('Fast & Furious', collectionQuery: 'The Fast and the Furious Collection', color: Color(0xFF0D47A1)),
    SagaDef('Mission: Impossible', collectionQuery: 'Mission: Impossible Collection', color: Color(0xFF37474F)),
    SagaDef('Jurassic Park', collectionQuery: 'Jurassic Park Collection', color: Color(0xFF33691E)),
    SagaDef('Pirates des Caraïbes', collectionQuery: 'Pirates of the Caribbean Collection', color: Color(0xFF3E2723)),
    SagaDef('Matrix', collectionQuery: 'The Matrix Collection', color: Color(0xFF1B5E20)),
    SagaDef('John Wick', collectionQuery: 'John Wick Collection', color: Color(0xFF212121)),
    SagaDef('Indiana Jones', collectionQuery: 'Indiana Jones Collection', color: Color(0xFF795548)),
    SagaDef('Retour vers le futur', collectionQuery: 'Back to the Future Collection', color: Color(0xFFE65100)),
    SagaDef('Dune', collectionQuery: 'Dune Collection', color: Color(0xFF8D6E63)),
    SagaDef('Avatar', collectionQuery: 'Avatar Collection', color: Color(0xFF006064)),
    SagaDef('Hunger Games', collectionQuery: 'The Hunger Games Collection', color: Color(0xFF4E342E)),
    SagaDef('Twilight', collectionQuery: 'The Twilight Collection', color: Color(0xFF263238)),
    SagaDef('Transformers', collectionQuery: 'Transformers Collection', color: Color(0xFF424242)),
    SagaDef('Rocky / Creed', collectionQuery: 'Rocky Collection', color: Color(0xFF8B0000)),
    SagaDef('Alien', collectionQuery: 'Alien Collection', color: Color(0xFF1C1C1C)),
    SagaDef('Terminator', collectionQuery: 'The Terminator Collection', color: Color(0xFF263238)),
    SagaDef('Toy Story', collectionQuery: 'Toy Story Collection', color: Color(0xFF1565C0)),
    SagaDef('Shrek', collectionQuery: 'Shrek Collection', color: Color(0xFF558B2F)),
    SagaDef('Moi, moche et méchant', collectionQuery: 'Despicable Me Collection', color: Color(0xFFF9A825)),
    SagaDef("L'Âge de glace", collectionQuery: 'Ice Age Collection', color: Color(0xFF4FC3F7)),
  ];

  static const seriesSagas = <SagaDef>[
    SagaDef('Game of Thrones', isTv: true, color: Color(0xFF3E2723), titles: [
      'Game of Thrones',
      'House of the Dragon',
      'A Knight of the Seven Kingdoms',
    ]),
    SagaDef('Star Wars', isTv: true, color: Color(0xFF111111), titles: [
      'The Mandalorian',
      'Andor',
      'Ahsoka',
      'The Book of Boba Fett',
      'Obi-Wan Kenobi',
      'The Acolyte',
      'Skeleton Crew',
      'Star Wars: The Clone Wars',
      'Star Wars: The Bad Batch',
    ]),
    SagaDef('Marvel', isTv: true, companyQuery: 'Marvel Studios', color: Color(0xFFB71C1C)),
    SagaDef('The Walking Dead', isTv: true, color: Color(0xFF33691E), titles: [
      'The Walking Dead',
      'Fear the Walking Dead',
      'The Walking Dead: Dead City',
      'The Walking Dead: Daryl Dixon',
      'The Walking Dead: The Ones Who Live',
      'Tales of the Walking Dead',
    ]),
    SagaDef('Breaking Bad', isTv: true, color: Color(0xFF2E7D32), titles: [
      'Breaking Bad',
      'Better Call Saul',
    ]),
    SagaDef('The Boys', isTv: true, color: Color(0xFF8B0000), titles: [
      'The Boys',
      'Gen V',
      'The Boys Presents: Diabolical',
    ]),
    SagaDef('DC', isTv: true, color: Color(0xFF0D47A1), titles: [
      'Peacemaker',
      'The Penguin',
      'Creature Commandos',
      'Lanterns',
    ]),
    SagaDef('Le Seigneur des anneaux', isTv: true, color: Color(0xFF5D4A1F), titles: [
      'The Lord of the Rings: The Rings of Power',
    ]),
    SagaDef('Yellowstone', isTv: true, color: Color(0xFF6D4C41), titles: [
      'Yellowstone',
      '1883',
      '1923',
    ]),
  ];

  static const movieStudios = <StudioDef>[
    StudioDef('Studio Ghibli', companyQuery: 'Studio Ghibli', color: Color(0xFF2C6FB7)),
    StudioDef('Pixar', companyQuery: 'Pixar', color: Color(0xFF0F1A2B)),
    StudioDef('Disney', companyQuery: 'Walt Disney Pictures', color: Color(0xFF0B1F4D)),
    StudioDef('Marvel Studios', companyQuery: 'Marvel Studios', color: Color(0xFFEC1D24)),
    StudioDef('DreamWorks Animation', companyQuery: 'DreamWorks Animation', color: Color(0xFF0B3D91)),
    StudioDef('Illumination', companyQuery: 'Illumination', color: Color(0xFFF6C700), tint: Colors.black),
    StudioDef('Lucasfilm', companyQuery: 'Lucasfilm Ltd.', color: Color(0xFF000000)),
    StudioDef('Warner Bros.', companyQuery: 'Warner Bros. Pictures', color: Color(0xFF0047AB)),
    StudioDef('Paramount', companyQuery: 'Paramount Pictures', color: Color(0xFF0A3D91)),
    StudioDef('Universal', companyQuery: 'Universal Pictures', color: Color(0xFF101010)),
    StudioDef('Columbia', companyQuery: 'Columbia Pictures', color: Color(0xFF5A1A1A)),
    StudioDef('20th Century', companyQuery: '20th Century Studios', color: Color(0xFF1F1F1F)),
    StudioDef('Legendary', companyQuery: 'Legendary Pictures', color: Color(0xFF2B2B2B)),
    StudioDef('A24', companyQuery: 'A24', color: Color(0xFF000000)),
    StudioDef('Blumhouse', companyQuery: 'Blumhouse Productions', color: Color(0xFF000000)),
    StudioDef('Gaumont', companyQuery: 'Gaumont', color: Color(0xFFC8102E)),
    StudioDef('Pathé', companyQuery: 'Pathé', color: Color(0xFFFFCC00), tint: Colors.black),
    StudioDef('Netflix', companyQuery: 'Netflix', color: Color(0xFF141414), tint: null),
  ];

  static const seriesStudios = <StudioDef>[
    StudioDef('Netflix', isTv: true, networkId: 213, color: Color(0xFF141414), tint: null),
    StudioDef('HBO', isTv: true, networkId: 49, color: Color(0xFF5822B4)),
    StudioDef('Apple TV', isTv: true, networkId: 2552, color: Color(0xFF000000)),
    StudioDef('Disney+', isTv: true, networkId: 2739, color: Color(0xFF0E1A3D)),
    StudioDef('Prime Video', isTv: true, networkId: 1024, color: Color(0xFF00A8E1)),
    StudioDef('Canal+', isTv: true, networkId: 285, color: Color(0xFF000000)),
    StudioDef('FX', isTv: true, networkId: 88, color: Color(0xFF111111)),
    StudioDef('AMC', isTv: true, networkId: 174, color: Color(0xFF111111)),
    StudioDef('Hulu', isTv: true, networkId: 453, color: Color(0xFF0B0C0F), tint: null),
    StudioDef('Paramount+', isTv: true, networkId: 4330, color: Color(0xFF0064FF)),
    StudioDef('Showtime', isTv: true, networkId: 67, color: Color(0xFFB10000)),
    StudioDef('BBC One', isTv: true, networkId: 4, color: Color(0xFF000000)),
  ];

  static const movieAwards = <AwardDef>[
    AwardDef('Oscars', 'Meilleur film', color: Color(0xFFB8860B), winners: [
      ('One Battle After Another', 2025),
      ('Anora', 2024),
      ('Oppenheimer', 2023),
      ('Everything Everywhere All at Once', 2022),
      ('CODA', 2021),
      ('Nomadland', 2020),
      ('Parasite', 2019),
      ('Green Book', 2018),
      ('The Shape of Water', 2017),
      ('Moonlight', 2016),
      ('Spotlight', 2015),
      ('Birdman', 2014),
      ('12 Years a Slave', 2013),
      ('Argo', 2012),
      ('The Artist', 2011),
      ("The King's Speech", 2010),
      ('The Hurt Locker', 2008),
      ('Slumdog Millionaire', 2008),
      ('No Country for Old Men', 2007),
      ('The Departed', 2006),
      ('Crash', 2004),
      ('Million Dollar Baby', 2004),
      ('The Lord of the Rings: The Return of the King', 2003),
      ('Chicago', 2002),
      ('A Beautiful Mind', 2001),
      ('Gladiator', 2000),
      ('American Beauty', 1999),
      ('Shakespeare in Love', 1998),
      ('Titanic', 1997),
      ('The English Patient', 1996),
      ('Braveheart', 1995),
      ('Forrest Gump', 1994),
      ("Schindler's List", 1993),
      ('Unforgiven', 1992),
      ('The Silence of the Lambs', 1991),
      ('Dances with Wolves', 1990),
    ]),
    AwardDef("Palme d'or", 'Festival de Cannes', color: Color(0xFF9E7B1E), winners: [
      ('Fjord', 2026),
      ('It Was Just an Accident', 2025),
      ('Anora', 2024),
      ('Anatomy of a Fall', 2023),
      ('Triangle of Sadness', 2022),
      ('Titane', 2021),
      ('Parasite', 2019),
      ('Shoplifters', 2018),
      ('The Square', 2017),
      ('I, Daniel Blake', 2016),
      ('Dheepan', 2015),
      ('Winter Sleep', 2014),
      ('Blue Is the Warmest Colour', 2013),
      ('Amour', 2012),
      ('The Tree of Life', 2011),
      ('Uncle Boonmee Who Can Recall His Past Lives', 2010),
      ('The White Ribbon', 2009),
      ('The Class', 2008),
      ('4 Months, 3 Weeks and 2 Days', 2007),
      ('The Wind That Shakes the Barley', 2006),
      ("L'Enfant", 2005),
      ('Fahrenheit 9/11', 2004),
      ('Elephant', 2003),
      ('The Pianist', 2002),
      ("The Son's Room", 2001),
      ('Dancer in the Dark', 2000),
    ]),
  ];

  static const seriesAwards = <AwardDef>[
    AwardDef('Emmy Awards', 'Meilleure série dramatique', isTv: true, color: Color(0xFFB8860B), winners: [
      ('The Pitt', 2025),
      ('Shōgun', 2024),
      ('Succession', 2018),
      ('The Crown', 2016),
      ("The Handmaid's Tale", 2017),
      ('Game of Thrones', 2011),
      ('Breaking Bad', 2008),
      ('Homeland', 2011),
      ('Mad Men', 2007),
      ('Lost', 2004),
      ('The Sopranos', 1999),
      ('24', 2001),
      ('The West Wing', 1999),
    ]),
    AwardDef('Emmy Awards', 'Meilleure comédie', isTv: true, color: Color(0xFF9E7B1E), winners: [
      ("Widow's Bay", 2026),
      ('The Studio', 2025),
      ('Hacks', 2021),
      ('The Bear', 2022),
      ('Ted Lasso', 2020),
      ("Schitt's Creek", 2015),
      ('Fleabag', 2016),
      ('The Marvelous Mrs. Maisel', 2017),
      ('Veep', 2012),
      ('Modern Family', 2009),
      ('30 Rock', 2006),
      ('The Office', 2005),
      ('Arrested Development', 2003),
    ]),
  ];

  static const directors = <String>[
    'Christopher Nolan',
    'Steven Spielberg',
    'Quentin Tarantino',
    'Martin Scorsese',
    'James Cameron',
    'Denis Villeneuve',
    'Ridley Scott',
    'David Fincher',
    'Hayao Miyazaki',
    'Peter Jackson',
    'Tim Burton',
    'Guillermo del Toro',
    'Clint Eastwood',
    'Paul Thomas Anderson',
    'Bong Joon-ho',
    'Wes Anderson',
    'Stanley Kubrick',
    'Francis Ford Coppola',
    'Luc Besson',
    'Jordan Peele',
    'Greta Gerwig',
    'Ryan Coogler',
  ];

  /// Créateurs de séries connus (onglet Séries).
  static const showrunners = <String>[
    'Vince Gilligan',
    'Ryan Murphy',
    'Shonda Rhimes',
    'Taylor Sheridan',
    'Mike Flanagan',
    'Noah Hawley',
    'Jesse Armstrong',
    'Matt Duffer',
    'Dan Levy',
    'Phoebe Waller-Bridge',
  ];
}
