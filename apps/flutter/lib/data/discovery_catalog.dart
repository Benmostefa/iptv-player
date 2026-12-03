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

  /// Autres collections à ajouter (ex. Le Hobbit avec Le Seigneur des anneaux).
  final List<String> extraCollections;

  /// Ordre chronologique de l'histoire (titre original, année de sortie),
  /// quand il diffère de l'ordre de sortie.
  final List<(String, int)> chronology;

  /// Présentation affichée en haut de la page de la saga.
  final String? description;

  final Color color;

  const SagaDef(
    this.name, {
    this.isTv = false,
    this.collectionQuery,
    this.companyQuery,
    this.titles = const [],
    this.extraCollections = const [],
    this.chronology = const [],
    this.description,
    this.color = const Color(0xFF1E3A5F),
  });
}

/// Studio (films) ou chaîne / plateforme (séries).
class StudioDef {
  final String name;
  final bool isTv;
  final String? companyQuery; // films : recherche par nom
  final int? networkId; // séries : identifiant TMDB de la chaîne

  /// Identifiant TMDB du studio (plus sûr que la recherche par nom).
  final int? companyId;

  /// Plateforme (films disponibles sur Netflix France, etc.).
  final int? watchProvider;

  /// Couleur de fond de la tuile (couleur de la marque).
  final Color color;

  /// Couleur appliquée au logo (blanc en général) ; null = couleurs d'origine.
  final Color? tint;

  const StudioDef(
    this.name, {
    this.isTv = false,
    this.companyQuery,
    this.networkId,
    this.companyId,
    this.watchProvider,
    this.color = const Color(0xFF1A1A1A),
    this.tint = Colors.white,
  });
}

/// Personnage (Batman, Spider-Man...) : tous ses films, via le mot-clé TMDB.
class CharacterDef {
  final String name;
  final String keyword;
  final Color color;

  /// Film dont l'affiche sert de photo dans le cercle.
  final String photoFrom;

  /// Films sûrs du personnage ("Titre|année"), ajoutés à la recherche.
  final List<String> titles;
  const CharacterDef(this.name, this.keyword, this.photoFrom,
      {this.color = const Color(0xFF263238), this.titles = const []});
}

/// Palmarès d'une récompense.
class AwardDef {
  final String name;
  final String subtitle;
  final bool isTv;
  /// (titre original, année). Films : année de SORTIE du film ;
  /// séries : année de la CÉRÉMONIE.
  final List<(String, int)> winners;
  final Color color;

  /// Écart entre l'année de sortie et la cérémonie (Oscars : +1).
  final int awardYearOffset;

  const AwardDef(
    this.name,
    this.subtitle, {
    required this.winners,
    this.isTv = false,
    this.color = const Color(0xFF8A6D1D),
    this.awardYearOffset = 0,
  });

  /// Nom court pour les étiquettes ("Oscar", "Emmy"...).
  String get shortName => name.replaceAll(' Awards', '').replaceAll('Oscars', 'Oscar');
}

class DiscoveryCatalog {
  DiscoveryCatalog._();

  static const movieSagas = <SagaDef>[
    SagaDef('Star Wars', collectionQuery: 'Star Wars Collection', titles: ['Rogue One: A Star Wars Story', 'Solo: A Star Wars Story', 'The Mandalorian and Grogu'], color: Color(0xFF111111), chronology: [
      ('Star Wars: Episode I - The Phantom Menace', 1999),
      ('Star Wars: Episode II - Attack of the Clones', 2002),
      ('Star Wars: Episode III - Revenge of the Sith', 2005),
      ('Solo: A Star Wars Story', 2018),
      ('Rogue One: A Star Wars Story', 2016),
      ('Star Wars', 1977),
      ('The Empire Strikes Back', 1980),
      ('Return of the Jedi', 1983),
      ('Star Wars: The Force Awakens', 2015),
      ('Star Wars: The Last Jedi', 2017),
      ('Star Wars: The Rise of Skywalker', 2019),
    ]),
    // Ordre chronologique officiel (frise Disney+, mise à jour en 2025).
    SagaDef('Marvel', companyQuery: 'Marvel Studios', color: Color(0xFFB71C1C),
        description: "L'univers cinématographique Marvel : Iron Man, Captain America, Thor, "
            'les Avengers, Spider-Man, les Gardiens de la Galaxie… Tous les films du studio, '
            "à regarder dans l'ordre de sortie ou dans l'ordre de l'histoire.",
        chronology: [
      ('Captain America: The First Avenger', 2011),
      ('The Fantastic Four: First Steps', 2025),
      ('Captain Marvel', 2019),
      ('Iron Man', 2008),
      ('Iron Man 2', 2010),
      ('The Incredible Hulk', 2008),
      ('Thor', 2011),
      ('The Avengers', 2012),
      ('Iron Man 3', 2013),
      ('Thor: The Dark World', 2013),
      ('Captain America: The Winter Soldier', 2014),
      ('Guardians of the Galaxy', 2014),
      ('Guardians of the Galaxy Vol. 2', 2017),
      ('Avengers: Age of Ultron', 2015),
      ('Ant-Man', 2015),
      ('Captain America: Civil War', 2016),
      ('Black Widow', 2021),
      ('Black Panther', 2018),
      ('Spider-Man: Homecoming', 2017),
      ('Doctor Strange', 2016),
      ('Thor: Ragnarok', 2017),
      ('Ant-Man and the Wasp', 2018),
      ('Avengers: Infinity War', 2018),
      ('Avengers: Endgame', 2019),
      ('Shang-Chi and the Legend of the Ten Rings', 2021),
      ('Eternals', 2021),
      ('Spider-Man: Far From Home', 2019),
      ('Spider-Man: No Way Home', 2021),
      ('Doctor Strange in the Multiverse of Madness', 2022),
      ('Black Panther: Wakanda Forever', 2022),
      ('Thor: Love and Thunder', 2022),
      ('The Marvels', 2023),
      ('Werewolf by Night', 2022),
      ('Ant-Man and the Wasp: Quantumania', 2023),
      ('Guardians of the Galaxy Vol. 3', 2023),
      ('Deadpool & Wolverine', 2024),
      ('Captain America: Brave New World', 2025),
      ('Thunderbolts*', 2025),
      ('Spider-Man: Brand New Day', 2026),
    ]),
    SagaDef('Harry Potter', collectionQuery: 'Harry Potter Collection', color: Color(0xFF4A3B1F)),
    SagaDef('DC Univers', color: Color(0xFF0476F2), description:
        "L'univers DC au cinéma : Superman, Batman, Wonder Woman, Aquaman, Flash… "
        "de Man of Steel (2013) à la nouvelle ère DC Studios.", titles: [
      'Man of Steel|2013',
      'Batman v Superman: Dawn of Justice|2016',
      'Suicide Squad|2016',
      'Wonder Woman|2017',
      'Justice League|2017',
      'Aquaman|2018',
      'Shazam!|2019',
      'Birds of Prey|2020',
      'Wonder Woman 1984|2020',
      "Zack Snyder's Justice League|2021",
      'The Suicide Squad|2021',
      'Black Adam|2022',
      'Shazam! Fury of the Gods|2023',
      'The Flash|2023',
      'Blue Beetle|2023',
      'Aquaman and the Lost Kingdom|2023',
      'Superman|2025',
    ]),
    SagaDef(
      'X-Men',
      collectionQuery: 'X-Men Collection',
      extraCollections: ['The Wolverine Collection', 'Deadpool Collection'],
      titles: ['The New Mutants'],
      color: Color(0xFF0D2A6B),
      description: "Nés avec un gène qui leur donne des pouvoirs, les mutants sont craints et rejetés par "
          "les humains. Le professeur Charles Xavier rêve d'une coexistence pacifique et forme les X-Men ; "
          "son ami devenu ennemi, Magnéto, pense que les mutants doivent dominer. Entre les deux, "
          "Wolverine cherche à retrouver son passé.",
      chronology: [
        ('X-Men: First Class', 2011),
        ('X-Men: Days of Future Past', 2014),
        ('X-Men Origins: Wolverine', 2009),
        ('X-Men: Apocalypse', 2016),
        ('Dark Phoenix', 2019),
        ('The New Mutants', 2020),
        ('X-Men', 2000),
        ('X2', 2003),
        ('X-Men: The Last Stand', 2006),
        ('The Wolverine', 2013),
        ('Deadpool', 2016),
        ('Deadpool 2', 2018),
        ('Logan', 2017),
        ('Deadpool & Wolverine', 2024),
      ],
    ),
    SagaDef(
      'La Terre du Milieu',
      collectionQuery: 'The Lord of the Rings Collection',
      extraCollections: ['The Hobbit Collection'],
      titles: ['The Lord of the Rings: The War of the Rohirrim'],
      color: Color(0xFF5D4A1F),
      chronology: [
        ('The Lord of the Rings: The War of the Rohirrim', 2024),
        ('The Hobbit: An Unexpected Journey', 2012),
        ('The Hobbit: The Desolation of Smaug', 2013),
        ('The Hobbit: The Battle of the Five Armies', 2014),
        ('The Lord of the Rings: The Fellowship of the Ring', 2001),
        ('The Lord of the Rings: The Two Towers', 2002),
        ('The Lord of the Rings: The Return of the King', 2003),
      ],
    ),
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
    SagaDef('Hunger Games', collectionQuery: 'The Hunger Games Collection', color: Color(0xFF4E342E), titles: [
      'The Hunger Games: The Ballad of Songbirds & Snakes',
      'The Hunger Games: Sunrise on the Reaping',
    ]),
    SagaDef('Twilight', collectionQuery: 'The Twilight Collection', color: Color(0xFF263238)),
    SagaDef('Transformers', collectionQuery: 'Transformers Collection', color: Color(0xFF424242)),
    SagaDef('Rocky / Creed', collectionQuery: 'Rocky Collection', extraCollections: ['Creed Collection'], color: Color(0xFF8B0000)),
    SagaDef('Alien', collectionQuery: 'Alien Collection', titles: ['Prometheus', 'Alien: Covenant', 'Alien: Romulus'], color: Color(0xFF1C1C1C)),
    SagaDef('Terminator', collectionQuery: 'The Terminator Collection', color: Color(0xFF263238)),
    SagaDef('Toy Story', collectionQuery: 'Toy Story Collection', color: Color(0xFF1565C0)),
    SagaDef('Shrek', collectionQuery: 'Shrek Collection', color: Color(0xFF558B2F)),
    SagaDef('Moi, moche et méchant', collectionQuery: 'Despicable Me Collection', color: Color(0xFFF9A825)),
    SagaDef("L'Âge de glace", collectionQuery: 'Ice Age Collection', color: Color(0xFF4FC3F7)),
  ];

  static const seriesSagas = <SagaDef>[
    SagaDef('Game of Thrones', isTv: true, color: Color(0xFF3E2723),
        description: 'Le monde de Westeros imaginé par George R. R. Martin : la série '
            "originale et ses préquelles sur la dynastie Targaryen et les chevaliers des "
            'Sept Couronnes.',
        titles: [
      'Game of Thrones',
      'House of the Dragon',
      'A Knight of the Seven Kingdoms',
    ], chronology: [
      ('House of the Dragon', 2022),
      ('A Knight of the Seven Kingdoms', 2026),
      ('Game of Thrones', 2011),
    ]),
    SagaDef('Star Wars', isTv: true, color: Color(0xFF111111),
        description: 'Les séries de la galaxie Star Wars, de la Haute République à '
            "l'après-Empire : The Mandalorian, Andor, Ahsoka, The Clone Wars…",
        titles: [
      'The Mandalorian',
      'Andor',
      'Ahsoka',
      'The Book of Boba Fett',
      'Obi-Wan Kenobi',
      'The Acolyte',
      'Skeleton Crew',
      'Star Wars: The Clone Wars',
      'Star Wars: The Bad Batch',
    ], chronology: [
      ('The Acolyte', 2024),
      ('Star Wars: The Clone Wars', 2008),
      ('Star Wars: The Bad Batch', 2021),
      ('Obi-Wan Kenobi', 2022),
      ('Andor', 2022),
      ('The Mandalorian', 2019),
      ('The Book of Boba Fett', 2021),
      ('Skeleton Crew', 2024),
      ('Ahsoka', 2023),
    ]),
    // Ordre chronologique officiel des séries Marvel (frise Disney+).
    SagaDef('Marvel', isTv: true, companyQuery: 'Marvel Studios', color: Color(0xFFB71C1C),
        description: 'Les séries Marvel Studios : Loki, WandaVision, Hawkeye, Moon Knight, '
            'Daredevil: Born Again… à suivre dans l\'ordre de sortie ou de l\'histoire.',
        chronology: [
      ('Eyes of Wakanda', 2025),
      ('Agent Carter', 2015),
      ('Loki', 2021),
      ('What If...?', 2021),
      ('WandaVision', 2021),
      ('The Falcon and the Winter Soldier', 2021),
      ('Hawkeye', 2021),
      ('Moon Knight', 2022),
      ('Ms. Marvel', 2022),
      ('She-Hulk: Attorney at Law', 2022),
      ('Secret Invasion', 2023),
      ('Echo', 2024),
      ('Agatha All Along', 2024),
      ('Daredevil: Born Again', 2025),
    ]),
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

  /// Personnages : un cercle par héros, un clic = tous ses films.
  static const characters = <CharacterDef>[
    CharacterDef('Batman', 'batman', 'The Batman|2022', color: Color(0xFF212121), titles: [
      'Batman|1989', 'Batman Returns|1992', 'Batman Forever|1995', 'Batman & Robin|1997',
      'Batman Begins|2005', 'The Dark Knight|2008', 'The Dark Knight Rises|2012',
      'Batman v Superman: Dawn of Justice|2016', 'Justice League|2017', 'The Lego Batman Movie|2017',
      "Zack Snyder's Justice League|2021", 'The Batman|2022', 'The Flash|2023',
    ]),
    CharacterDef('Spider-Man', 'spider-man', 'Spider-Man: No Way Home|2021', color: Color(0xFFC62828), titles: [
      'Spider-Man|2002', 'Spider-Man 2|2004', 'Spider-Man 3|2007', 'The Amazing Spider-Man|2012',
      'The Amazing Spider-Man 2|2014', 'Captain America: Civil War|2016', 'Spider-Man: Homecoming|2017',
      'Avengers: Infinity War|2018', 'Spider-Man: Into the Spider-Verse|2018', 'Avengers: Endgame|2019',
      'Spider-Man: Far From Home|2019', 'Spider-Man: No Way Home|2021', 'Spider-Man: Across the Spider-Verse|2023',
      'Spider-Man: Brand New Day|2026',
    ]),
    CharacterDef('Superman', 'superman', 'Man of Steel|2013', color: Color(0xFF1565C0), titles: [
      'Superman|1978', 'Superman II|1980', 'Superman III|1983', 'Superman IV: The Quest for Peace|1987',
      'Superman Returns|2006', 'Man of Steel|2013', 'Batman v Superman: Dawn of Justice|2016',
      'Justice League|2017', "Zack Snyder's Justice League|2021", 'Superman|2025',
    ]),
    CharacterDef('Joker', 'joker', 'Joker|2019', color: Color(0xFF6A1B9A), titles: [
      'Batman|1989', 'The Dark Knight|2008', 'Suicide Squad|2016', 'Joker|2019', 'Joker: Folie à Deux|2024',
    ]),
    CharacterDef('Wonder Woman', 'wonder woman', 'Wonder Woman|2017', color: Color(0xFFB8860B), titles: [
      'Batman v Superman: Dawn of Justice|2016', 'Wonder Woman|2017', 'Justice League|2017',
      'Wonder Woman 1984|2020', "Zack Snyder's Justice League|2021",
    ]),
    CharacterDef('Iron Man', 'iron man', 'Iron Man|2008', color: Color(0xFFB71C1C)),
    CharacterDef('Captain America', 'captain america', 'Captain America: The Winter Soldier', color: Color(0xFF0D47A1)),
    CharacterDef('Thor', 'thor', 'Thor: Ragnarok|2017', color: Color(0xFF455A64)),
    CharacterDef('Hulk', 'hulk', 'The Incredible Hulk|2008', color: Color(0xFF2E7D32)),
    CharacterDef('Wolverine', 'wolverine', 'Logan|2017', color: Color(0xFFF9A825)),
    CharacterDef('Deadpool', 'deadpool', 'Deadpool', color: Color(0xFF8E0000)),
    CharacterDef('Venom', 'venom', 'Venom', color: Color(0xFF000000)),
    CharacterDef('Harley Quinn', 'harley quinn', 'Birds of Prey|2020', color: Color(0xFFAD1457)),
    CharacterDef('Aquaman', 'aquaman', 'Aquaman|2018', color: Color(0xFF00695C)),
    CharacterDef('Flash', 'the flash', 'The Flash|2023', color: Color(0xFFD84315)),
    CharacterDef('Black Panther', 'black panther', 'Black Panther|2018', color: Color(0xFF311B92)),
    CharacterDef('James Bond', 'james bond', 'Skyfall|2012', color: Color(0xFF263238)),
    CharacterDef('Dark Vador', 'darth vader', 'Star Wars|1977', color: Color(0xFF000000)),
    CharacterDef('Godzilla', 'godzilla', 'Godzilla x Kong: The New Empire', color: Color(0xFF1B5E20)),
    CharacterDef('Sherlock Holmes', 'sherlock holmes', 'Sherlock Holmes|2009', color: Color(0xFF4E342E)),
  ];

  static const movieStudios = <StudioDef>[
    StudioDef('Studio Ghibli', companyQuery: 'Studio Ghibli', companyId: 10342, color: Color(0xFF2C6FB7)),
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
    StudioDef('Netflix', companyQuery: 'Netflix', watchProvider: 8, color: Color(0xFF141414), tint: null),
  ];

  static const seriesStudios = <StudioDef>[
    StudioDef('Netflix', isTv: true, networkId: 213, color: Color(0xFF141414), tint: null),
    StudioDef('HBO', isTv: true, networkId: 49, color: Color(0xFF5822B4)),
    StudioDef('Apple TV', isTv: true, networkId: 2552, color: Color(0xFF000000)),
    StudioDef('Disney+', isTv: true, networkId: 2739, color: Color(0xFF0E1A3D)),
    StudioDef('Prime Video', isTv: true, networkId: 1024, color: Color(0xFF00A8E1)),
    StudioDef('Canal+', isTv: true, networkId: 285, color: Color(0xFFFFFFFF), tint: null),
    StudioDef('FX', isTv: true, networkId: 88, color: Color(0xFF111111)),
    StudioDef('AMC', isTv: true, networkId: 174, color: Color(0xFF111111)),
    StudioDef('Hulu', isTv: true, networkId: 453, color: Color(0xFF0B0C0F), tint: null),
    StudioDef('Paramount+', isTv: true, networkId: 4330, color: Color(0xFF0064FF)),
    StudioDef('Showtime', isTv: true, networkId: 67, color: Color(0xFFB10000)),
    StudioDef('BBC One', isTv: true, networkId: 4, color: Color(0xFFFFFFFF), tint: null),
  ];

  static const movieAwards = <AwardDef>[
    AwardDef('Oscars', 'Meilleur film', color: Color(0xFFB8860B), awardYearOffset: 1, winners: [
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
      ('Entre les murs', 2008),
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
      ('The Pitt', 2026),
      ('The Pitt', 2025),
      ('Shōgun', 2024),
      ('Succession', 2023),
      ('Succession', 2022),
      ('The Crown', 2021),
      ('Succession', 2020),
      ('Game of Thrones', 2019),
      ('Game of Thrones', 2018),
      ("The Handmaid's Tale", 2017),
      ('Game of Thrones', 2016),
      ('Game of Thrones', 2015),
      ('Breaking Bad', 2014),
      ('Breaking Bad', 2013),
      ('Homeland', 2012),
      ('Mad Men', 2011),
      ('Mad Men', 2010),
      ('Mad Men', 2009),
      ('Mad Men', 2008),
      ('The Sopranos', 2007),
      ('24', 2006),
      ('Lost', 2005),
      ('The Sopranos', 2004),
    ]),
    AwardDef('Emmy Awards', 'Meilleure comédie', isTv: true, color: Color(0xFF9E7B1E), winners: [
      ("Widow's Bay", 2026),
      ('The Studio', 2025),
      ('Hacks', 2024),
      ('The Bear', 2023),
      ('Ted Lasso', 2022),
      ('Ted Lasso', 2021),
      ("Schitt's Creek", 2020),
      ('Fleabag', 2019),
      ('The Marvelous Mrs. Maisel', 2018),
      ('Veep', 2017),
      ('Veep', 2016),
      ('Veep', 2015),
      ('Modern Family', 2014),
      ('Modern Family', 2013),
      ('Modern Family', 2012),
      ('Modern Family', 2011),
      ('Modern Family', 2010),
      ('30 Rock', 2009),
      ('30 Rock', 2008),
      ('30 Rock', 2007),
      ('The Office', 2006),
    ]),
    AwardDef('Golden Globes', 'Meilleure série dramatique', isTv: true, color: Color(0xFF7A5C12), winners: [
      ('The Pitt', 2026),
      ('Shōgun', 2025),
      ('Succession', 2024),
      ('House of the Dragon', 2023),
      ('Succession', 2022),
      ('The Crown', 2021),
      ('Succession', 2020),
      ('The Americans', 2019),
      ("The Handmaid's Tale", 2018),
      ('The Crown', 2017),
      ('Mr. Robot', 2016),
      ('The Affair', 2015),
      ('Breaking Bad', 2014),
      ('Homeland', 2013),
      ('Homeland', 2012),
    ]),
    AwardDef('Golden Globes', 'Meilleure comédie', isTv: true, color: Color(0xFF6B5014), winners: [
      ('The Studio', 2026),
      ('Hacks', 2025),
      ('The Bear', 2024),
      ('Abbott Elementary', 2023),
      ('Hacks', 2022),
      ("Schitt's Creek", 2021),
      ('Fleabag', 2020),
      ('The Kominsky Method', 2019),
      ('The Marvelous Mrs. Maisel', 2018),
      ('Atlanta', 2017),
      ('Mozart in the Jungle', 2016),
      ('Transparent', 2015),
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
