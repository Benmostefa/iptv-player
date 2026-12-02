import 'package:another_iptv_player/data/saga_lore_more.dart';
import 'package:flutter/material.dart';

/// Personnage d'une saga. [actor] sert à récupérer la photo sur TMDB.
class LoreCharacter {
  final String name;
  final String? alias;
  final String? actor;
  final String bio;
  final Color color;
  const LoreCharacter(this.name, this.bio, {this.alias, this.actor, this.color = const Color(0xFFB71C1C)});
}

enum LoreVisual { gem, saber, ring, emblem }

/// Objet, lieu ou groupe important (Pierres d'Infinité, maisons...).
class LoreItem {
  final String name;
  final String? subtitle;
  final String description;
  final String? where;
  final Color color;
  final LoreVisual visual;
  const LoreItem(
    this.name,
    this.description, {
    this.subtitle,
    this.where,
    this.color = const Color(0xFF90CAF9),
    this.visual = LoreVisual.gem,
  });
}

class LoreSection {
  final String title;
  final IconData icon;
  final String? intro;
  final List<LoreCharacter> characters;
  final List<LoreItem> items;
  const LoreSection(this.title, this.icon, {this.intro, this.characters = const [], this.items = const []});
}

class SagaLore {
  final String tagline;
  final String intro;
  final Color accent;
  final List<LoreSection> sections;
  const SagaLore({required this.tagline, required this.intro, required this.accent, required this.sections});

  /// Univers d'une saga ("Nom" ou "Nom|tv"), s'il existe.
  static SagaLore? of(String name, bool isTv) {
    final key = isTv ? '$name|tv' : name;
    return _all[key] ?? moreSagaLore[key] ?? _all[name] ?? moreSagaLore[name];
  }
}

const _marvel = SagaLore(
  tagline: "L'univers cinématographique Marvel",
  intro: "Depuis Iron Man en 2008, des dizaines de films et de séries racontent une seule et même histoire : "
      "des héros que tout oppose apprennent à se battre ensemble, jusqu'au choc contre Thanos et sa quête "
      "des six Pierres d'Infinité, puis l'ouverture du Multivers.",
  accent: Color(0xFFE53935),
  sections: [
    LoreSection(
      'Les héros',
      Icons.shield,
      intro: 'Les Avengers et leurs alliés, de la Phase 1 à aujourd\'hui.',
      characters: [
        LoreCharacter('Iron Man', "Génie, milliardaire et marchand d'armes, Tony Stark se fabrique une armure pour s'évader "
            "d'une grotte en Afghanistan. Il fonde les Avengers et se sacrifie pour vaincre Thanos.",
            alias: 'Tony Stark', actor: 'Robert Downey Jr.', color: Color(0xFFD32F2F)),
        LoreCharacter('Captain America', "Soldat chétif transformé par le sérum du super-soldat, Steve Rogers se réveille "
            "après 70 ans dans la glace. Il incarne les valeurs des Avengers et finit par passer le bouclier.",
            alias: 'Steve Rogers', actor: 'Chris Evans', color: Color(0xFF1565C0)),
        LoreCharacter('Thor', "Prince d'Asgard banni sur Terre pour son arrogance, il apprend l'humilité. "
            "Il perd sa famille, son monde et son marteau, mais reste le dieu du tonnerre.",
            alias: "Dieu du tonnerre", actor: 'Chris Hemsworth', color: Color(0xFF0277BD)),
        LoreCharacter('Hulk', "Le scientifique Bruce Banner, exposé aux rayons gamma, se transforme en géant vert "
            "quand la colère le submerge. Il finit par réunir l'intelligence de Banner et la force de Hulk.",
            alias: 'Bruce Banner', actor: 'Mark Ruffalo', color: Color(0xFF2E7D32)),
        LoreCharacter('Black Widow', "Espionne formée dans la Chambre Rouge russe, Natasha Romanoff rejoint le SHIELD "
            "pour effacer son passé. Elle donne sa vie sur Vormir pour obtenir la Pierre de l'Âme.",
            alias: 'Natasha Romanoff', actor: 'Scarlett Johansson', color: Color(0xFF424242)),
        LoreCharacter('Hawkeye', "Archer d'élite au regard infaillible, Clint Barton est l'humain parmi les dieux. "
            "Après le Blip, il devient Ronin avant de transmettre son arc à Kate Bishop.",
            alias: 'Clint Barton', actor: 'Jeremy Renner', color: Color(0xFF6A1B9A)),
        LoreCharacter('Spider-Man', "Peter Parker, lycéen du Queens mordu par une araignée, est pris sous l'aile de Tony Stark. "
            "Pour sauver le Multivers, il accepte que le monde entier oublie qui il est.",
            alias: 'Peter Parker', actor: 'Tom Holland', color: Color(0xFFC62828)),
        LoreCharacter('Doctor Strange', "Neurochirurgien brillant aux mains brisées, Stephen Strange devient le Sorcier Suprême. "
            "Gardien de la Pierre du Temps, il a vu les 14 000 605 futurs possibles.",
            alias: 'Stephen Strange', actor: 'Benedict Cumberbatch', color: Color(0xFF4527A0)),
        LoreCharacter('Black Panther', "Roi du Wakanda, nation africaine cachée et riche en vibranium. "
            "T'Challa ouvre son pays au monde ; sa sœur Shuri reprend ensuite le manteau.",
            alias: "T'Challa", actor: 'Chadwick Boseman', color: Color(0xFF311B92)),
        LoreCharacter('Captain Marvel', "Pilote de l'US Air Force exposée à l'énergie de la Pierre de l'Espace, "
            "Carol Danvers devient l'une des héroïnes les plus puissantes de l'univers.",
            alias: 'Carol Danvers', actor: 'Brie Larson', color: Color(0xFF1A237E)),
        LoreCharacter('Ant-Man', "Ancien cambrioleur, Scott Lang enfile une combinaison qui rétrécit. "
            "Coincé dans le royaume quantique, il y trouve l'idée du voyage dans le temps.",
            alias: 'Scott Lang', actor: 'Paul Rudd', color: Color(0xFFB71C1C)),
        LoreCharacter('Scarlet Witch', "Wanda Maximoff reçoit ses pouvoirs de la Pierre de l'Esprit. "
            "Dévastée par la perte de Vision, elle crée la ville illusoire de WandaVision.",
            alias: 'Wanda Maximoff', actor: 'Elizabeth Olsen', color: Color(0xFFAD1457)),
        LoreCharacter('Star-Lord', "Enlevé enfant par des pirates de l'espace, Peter Quill mène les Gardiens de la Galaxie, "
            "une bande de marginaux devenue famille.",
            alias: 'Peter Quill', actor: 'Chris Pratt', color: Color(0xFFE65100)),
        LoreCharacter('Loki', "Frère adoptif de Thor et dieu de la malice. D'abord ennemi des Avengers, "
            "il devient le gardien de l'arbre du temps, au cœur du Multivers.",
            alias: 'Dieu de la malice', actor: 'Tom Hiddleston', color: Color(0xFF2E7D32)),
      ],
    ),
    LoreSection(
      'Les Pierres d\'Infinité',
      Icons.diamond,
      intro: "Avant la création de l'univers existaient six singularités. Le Big Bang les a projetées "
          "à travers le cosmos sous forme de pierres. Réunies dans le Gant de l'Infini, elles permettent "
          "d'effacer la moitié de toute vie d'un claquement de doigts.",
      items: [
        LoreItem('Pierre de l\'Espace', "Permet de se téléporter n'importe où dans l'univers et d'ouvrir des portails.",
            subtitle: "Maîtrise de l'espace", where: 'Cachée dans le Tesseract — Captain America : First Avenger, Avengers',
            color: Color(0xFF2979FF)),
        LoreItem('Pierre de l\'Esprit', "Contrôle les pensées et amplifie l'esprit ; elle a donné vie à Vision et ses pouvoirs à Wanda.",
            subtitle: "Contrôle de l'esprit", where: 'Dans le sceptre de Loki, puis dans le front de Vision',
            color: Color(0xFFFFD600)),
        LoreItem('Pierre de Réalité', "Transforme la matière et réécrit la réalité selon la volonté de celui qui la porte.",
            subtitle: 'Modifier la réalité', where: "Sous forme liquide, l'Éther — Thor : Le Monde des ténèbres",
            color: Color(0xFFE53935)),
        LoreItem('Pierre de Pouvoir', "Concentre une énergie capable de raser des planètes entières.",
            subtitle: 'Puissance pure', where: "Dans l'Orbe sur Morag — Les Gardiens de la Galaxie",
            color: Color(0xFFAA00FF)),
        LoreItem('Pierre du Temps', "Permet d'accélérer, de remonter ou de figer le temps, et de voir les futurs possibles.",
            subtitle: 'Contrôle du temps', where: "Dans l'Œil d'Agamotto — Doctor Strange",
            color: Color(0xFF00C853)),
        LoreItem('Pierre de l\'Âme', "La plus mystérieuse : elle exige le sacrifice d'un être aimé pour être obtenue.",
            subtitle: 'Pouvoir sur les âmes', where: 'Sur Vormir — Avengers : Infinity War',
            color: Color(0xFFFF6D00)),
      ],
    ),
    LoreSection(
      'Les objets légendaires',
      Icons.auto_awesome,
      items: [
        LoreItem('Le Gant de l\'Infini', "Forgé à Nidavellir pour Thanos, il permet de réunir les six pierres.",
            where: 'Avengers : Infinity War', color: Color(0xFFFFB300), visual: LoreVisual.emblem),
        LoreItem('Mjolnir', "Le marteau de Thor ne peut être soulevé que par une personne digne. Captain America en fait partie.",
            where: 'Thor, Avengers : Endgame', color: Color(0xFF90A4AE), visual: LoreVisual.emblem),
        LoreItem('Stormbreaker', "Hache forgée au cœur d'une étoile mourante, capable d'invoquer le Bifrost.",
            where: 'Avengers : Infinity War', color: Color(0xFF8D6E63), visual: LoreVisual.emblem),
        LoreItem('Le bouclier de Captain America', "En vibranium du Wakanda, il absorbe tous les chocs. Sam Wilson le porte aujourd'hui.",
            where: 'Captain America, Falcon et le Soldat de l\'Hiver', color: Color(0xFF1565C0), visual: LoreVisual.emblem),
      ],
    ),
    LoreSection(
      'Les grandes étapes',
      Icons.timeline,
      items: [
        LoreItem('Phase 1 — Avengers Assemble', "Les héros apparaissent un par un, puis s'unissent face à Loki à New York.",
            where: '2008 – 2012', color: Color(0xFFEF5350), visual: LoreVisual.emblem),
        LoreItem('Phase 2', "Le SHIELD tombe, les Gardiens de la Galaxie entrent en scène et Ultron menace la Terre.",
            where: '2013 – 2015', color: Color(0xFFAB47BC), visual: LoreVisual.emblem),
        LoreItem('Phase 3 — La Saga de l\'Infini', "Les Avengers se déchirent, puis affrontent Thanos dans Infinity War et Endgame.",
            where: '2016 – 2019', color: Color(0xFFFFA726), visual: LoreVisual.emblem),
        LoreItem('Phases 4 à 6 — La Saga du Multivers', "Après le Blip, de nouveaux héros surgissent et les réalités parallèles s'ouvrent.",
            where: '2021 – aujourd\'hui', color: Color(0xFF26C6DA), visual: LoreVisual.emblem),
      ],
    ),
  ],
);

const _harryPotter = SagaLore(
  tagline: 'Le monde des sorciers',
  intro: "Le jour de ses onze ans, Harry apprend qu'il est un sorcier et que le mage noir Voldemort a tué ses parents. "
      "Pendant sept années à Poudlard, il se prépare sans le savoir à l'affronter pour de bon.",
  accent: Color(0xFFFFC107),
  sections: [
    LoreSection('Les personnages', Icons.people, characters: [
      LoreCharacter('Harry Potter', "Le Survivant. Sa cicatrice en forme d'éclair le relie à Voldemort, dont il porte sans le savoir un fragment d'âme.",
          actor: 'Daniel Radcliffe', color: Color(0xFFB71C1C)),
      LoreCharacter('Hermione Granger', "Née de parents moldus, la sorcière la plus brillante de sa génération. Sans elle, Harry n'aurait pas survécu.",
          actor: 'Emma Watson', color: Color(0xFFAD1457)),
      LoreCharacter('Ron Weasley', "Le meilleur ami fidèle, sixième enfant d'une famille de sorciers modeste et chaleureuse.",
          actor: 'Rupert Grint', color: Color(0xFFE65100)),
      LoreCharacter('Albus Dumbledore', "Directeur de Poudlard, le seul sorcier que Voldemort ait jamais craint. Il prépare Harry à son destin.",
          actor: 'Michael Gambon', color: Color(0xFF4527A0)),
      LoreCharacter('Severus Rogue', "Professeur de potions détesté, agent double… et amoureux de Lily Potter depuis toujours.",
          actor: 'Alan Rickman', color: Color(0xFF1B5E20)),
      LoreCharacter('Lord Voldemort', "Tom Jedusor, mage noir obsédé par l'immortalité, qui a découpé son âme en sept.",
          actor: 'Ralph Fiennes', color: Color(0xFF263238)),
      LoreCharacter('Rubeus Hagrid', "Garde-chasse demi-géant au grand cœur, c'est lui qui annonce à Harry qu'il est un sorcier.",
          actor: 'Robbie Coltrane', color: Color(0xFF5D4037)),
      LoreCharacter('Sirius Black', "Parrain de Harry, injustement enfermé à Azkaban pendant douze ans.",
          actor: 'Gary Oldman', color: Color(0xFF37474F)),
      LoreCharacter('Drago Malefoy', "Rival de Harry à Serpentard, pris au piège entre sa famille et sa conscience.",
          actor: 'Tom Felton', color: Color(0xFF2E7D32)),
    ]),
    LoreSection('Les quatre maisons', Icons.castle, items: [
      LoreItem('Gryffondor', 'Courage, audace et chevalerie.', where: 'Harry, Hermione, Ron', color: Color(0xFFC62828), visual: LoreVisual.emblem),
      LoreItem('Serpentard', 'Ambition, ruse et détermination.', where: 'Drago, Rogue, Voldemort', color: Color(0xFF2E7D32), visual: LoreVisual.emblem),
      LoreItem('Serdaigle', 'Intelligence, sagesse et créativité.', where: 'Luna Lovegood, Cho Chang', color: Color(0xFF1565C0), visual: LoreVisual.emblem),
      LoreItem('Poufsouffle', 'Loyauté, patience et travail.', where: 'Cedric Diggory', color: Color(0xFFFBC02D), visual: LoreVisual.emblem),
    ]),
    LoreSection('Les Horcruxes', Icons.dangerous,
        intro: "Pour devenir immortel, Voldemort a caché des morceaux de son âme dans des objets. Tous doivent être détruits pour le vaincre.",
        items: [
          LoreItem('Le journal de Tom Jedusor', 'Détruit par Harry avec un crochet de Basilic.', where: 'La Chambre des secrets', color: Color(0xFF6D4C41), visual: LoreVisual.ring),
          LoreItem('La bague des Gaunt', 'Détruite par Dumbledore, qui en garde une main maudite.', where: 'Le Prince de sang-mêlé', color: Color(0xFF424242), visual: LoreVisual.ring),
          LoreItem('Le médaillon de Serpentard', 'Détruit par Ron avec l\'épée de Gryffondor.', where: 'Les Reliques de la Mort, partie 1', color: Color(0xFF2E7D32), visual: LoreVisual.ring),
          LoreItem('La coupe de Poufsouffle', 'Détruite par Hermione dans la Chambre des secrets.', where: 'Les Reliques de la Mort, partie 2', color: Color(0xFFFBC02D), visual: LoreVisual.ring),
          LoreItem('Le diadème de Serdaigle', 'Détruit par le Feudeymon dans la Salle sur Demande.', where: 'Les Reliques de la Mort, partie 2', color: Color(0xFF1565C0), visual: LoreVisual.ring),
          LoreItem('Nagini', 'Le serpent de Voldemort, tué par Neville Londubat.', where: 'Les Reliques de la Mort, partie 2', color: Color(0xFF558B2F), visual: LoreVisual.ring),
          LoreItem('Harry lui-même', 'Le fragment involontaire, détruit par Voldemort dans la Forêt interdite.', where: 'Les Reliques de la Mort, partie 2', color: Color(0xFFB71C1C), visual: LoreVisual.ring),
        ]),
    LoreSection('Les Reliques de la Mort', Icons.change_history,
        intro: 'Trois objets légendaires qui, réunis, feraient de leur possesseur le Maître de la Mort.',
        items: [
          LoreItem('La Baguette de sureau', 'La baguette la plus puissante qui ait jamais existé.', where: 'Dumbledore, puis Harry', color: Color(0xFF8D6E63), visual: LoreVisual.saber),
          LoreItem('La Pierre de résurrection', 'Fait revenir l\'ombre des êtres disparus.', where: 'Dans le Vif d\'or', color: Color(0xFF616161)),
          LoreItem('La Cape d\'invisibilité', 'Rend invisible, et ne s\'use jamais. Transmise dans la famille Potter.', where: 'Harry, depuis le premier film', color: Color(0xFF90A4AE), visual: LoreVisual.emblem),
        ]),
  ],
);

const _starWars = SagaLore(
  tagline: 'Il y a bien longtemps, dans une galaxie lointaine, très lointaine…',
  intro: "La saga Skywalker suit trois générations d'une même famille, de la chute de la République à la naissance "
      "de l'Empire puis à sa défaite, dans le combat éternel entre les Jedi et les Sith.",
  accent: Color(0xFFFFE81F),
  sections: [
    LoreSection('Les personnages', Icons.people, characters: [
      LoreCharacter('Luke Skywalker', "Fermier de Tatooine devenu Jedi, il ramène son père vers la lumière.", actor: 'Mark Hamill', color: Color(0xFF1E88E5)),
      LoreCharacter('Leia Organa', "Princesse d'Alderaan, cheffe de la Rébellion puis générale de la Résistance.", actor: 'Carrie Fisher', color: Color(0xFFF5F5F5)),
      LoreCharacter('Han Solo', "Contrebandier au grand cœur, pilote du Faucon Millenium avec Chewbacca.", actor: 'Harrison Ford', color: Color(0xFF8D6E63)),
      LoreCharacter('Dark Vador', "Anakin Skywalker, l'Élu de la prophétie, bascule du côté obscur pour sauver Padmé.", alias: 'Anakin Skywalker', actor: 'Hayden Christensen', color: Color(0xFFD50000)),
      LoreCharacter('Obi-Wan Kenobi', "Maître d'Anakin puis protecteur de Luke, il veille sur Tatooine pendant vingt ans.", actor: 'Ewan McGregor', color: Color(0xFF1565C0)),
      LoreCharacter('Padmé Amidala', "Reine puis sénatrice de Naboo, épouse secrète d'Anakin et mère des jumeaux.", actor: 'Natalie Portman', color: Color(0xFF6A1B9A)),
      LoreCharacter('Palpatine', "Sénateur devenu Empereur, Seigneur Sith qui manipule toute la galaxie.", alias: 'Dark Sidious', actor: 'Ian McDiarmid', color: Color(0xFF212121)),
      LoreCharacter('Rey', "Ferrailleuse de Jakku qui découvre sa force et choisit le nom de Skywalker.", actor: 'Daisy Ridley', color: Color(0xFFFFB300)),
      LoreCharacter('Kylo Ren', "Ben Solo, fils de Han et Leia, attiré par l'ombre de son grand-père.", alias: 'Ben Solo', actor: 'Adam Driver', color: Color(0xFFB71C1C)),
      LoreCharacter('Le Mandalorien', "Chasseur de primes solitaire qui protège Grogu à travers la galaxie.", alias: 'Din Djarin', actor: 'Pedro Pascal', color: Color(0xFF78909C)),
    ]),
    LoreSection('Les sabres laser', Icons.flash_on,
        intro: "Le cristal kyber choisit son Jedi ; sa couleur dit beaucoup de son porteur.",
        items: [
          LoreItem('Bleu', 'Les Jedi gardiens, qui maîtrisent le combat.', where: 'Anakin, Obi-Wan, Luke', color: Color(0xFF2979FF), visual: LoreVisual.saber),
          LoreItem('Vert', 'Les Jedi consulaires, proches de la Force et de la sagesse.', where: 'Yoda, Qui-Gon, Luke', color: Color(0xFF00E676), visual: LoreVisual.saber),
          LoreItem('Violet', 'Un équilibre rare entre lumière et obscurité.', where: 'Mace Windu', color: Color(0xFFD500F9), visual: LoreVisual.saber),
          LoreItem('Rouge', 'Un cristal « saigné » par la colère des Sith.', where: 'Vador, Palpatine, Kylo Ren', color: Color(0xFFFF1744), visual: LoreVisual.saber),
          LoreItem('Jaune', 'Les sentinelles du Temple Jedi.', where: 'Rey', color: Color(0xFFFFEA00), visual: LoreVisual.saber),
          LoreItem('Sabre noir', 'Arme ancestrale qui donne le droit de régner sur Mandalore.', where: 'The Mandalorian', color: Color(0xFFECEFF1), visual: LoreVisual.saber),
        ]),
    LoreSection('Les grandes ères', Icons.timeline, items: [
      LoreItem('La Haute République', "L'âge d'or des Jedi, des siècles avant les films.", where: 'The Acolyte', color: Color(0xFFFFD54F), visual: LoreVisual.emblem),
      LoreItem('La Chute des Jedi', 'La guerre des clones et la trahison de l\'Ordre 66.', where: 'Épisodes I à III', color: Color(0xFF42A5F5), visual: LoreVisual.emblem),
      LoreItem('Le règne de l\'Empire', 'La Rébellion naît dans l\'ombre.', where: 'Andor, Rogue One, Épisode IV', color: Color(0xFF9E9E9E), visual: LoreVisual.emblem),
      LoreItem('La Nouvelle République', 'Après la chute de l\'Empire, la galaxie reste instable.', where: 'The Mandalorian, Ahsoka', color: Color(0xFF66BB6A), visual: LoreVisual.emblem),
      LoreItem('Le Premier Ordre', 'Les héritiers de l\'Empire contre la Résistance.', where: 'Épisodes VII à IX', color: Color(0xFFEF5350), visual: LoreVisual.emblem),
    ]),
  ],
);

const _middleEarth = SagaLore(
  tagline: 'Un Anneau pour les gouverner tous',
  intro: "Le Seigneur des Ténèbres Sauron a forgé en secret un anneau pour dominer tous les autres. "
      "Des siècles plus tard, il tombe entre les mains d'un hobbit, Bilbon, puis de son neveu Frodon, "
      "chargé de le détruire dans les flammes de la Montagne du Destin.",
  accent: Color(0xFFFFC107),
  sections: [
    LoreSection('La Communauté et ses alliés', Icons.people, characters: [
      LoreCharacter('Frodon Sessac', "Hobbit de la Comté qui porte l'Anneau jusqu'au Mordor.", actor: 'Elijah Wood', color: Color(0xFF2E7D32)),
      LoreCharacter('Gandalf', "Magicien gris puis blanc, guide de la Communauté et ennemi de Sauron.", actor: 'Ian McKellen', color: Color(0xFF9E9E9E)),
      LoreCharacter('Aragorn', "Rôdeur du Nord, héritier du trône du Gondor.", actor: 'Viggo Mortensen', color: Color(0xFF5D4037)),
      LoreCharacter('Samsagace Gamgie', "Le jardinier fidèle sans qui Frodon n'aurait jamais réussi.", actor: 'Sean Astin', color: Color(0xFF795548)),
      LoreCharacter('Legolas', "Prince elfe de la Forêt Noire, archer hors pair.", actor: 'Orlando Bloom', color: Color(0xFF7CB342)),
      LoreCharacter('Gimli', "Nain fier et têtu, devenu l'ami inséparable de Legolas.", actor: 'John Rhys-Davies', color: Color(0xFFBF360C)),
      LoreCharacter('Gollum', "Sméagol, rongé par cinq siècles de possession de l'Anneau.", actor: 'Andy Serkis', color: Color(0xFF607D8B)),
      LoreCharacter('Bilbon Sacquet', "Le hobbit qui a trouvé l'Anneau lors de son voyage avec les nains.", actor: 'Martin Freeman', color: Color(0xFF8D6E63)),
      LoreCharacter('Thorin Écu-de-Chêne', "Roi nain en exil qui veut reprendre la Montagne Solitaire au dragon Smaug.", actor: 'Richard Armitage', color: Color(0xFF1565C0)),
      LoreCharacter('Galadriel', "Dame de la Lórien, l'une des plus anciennes et puissantes elfes.", actor: 'Cate Blanchett', color: Color(0xFFE0E0E0)),
    ]),
    LoreSection('Les Anneaux de pouvoir', Icons.radio_button_unchecked,
        intro: 'Dix-neuf anneaux furent donnés aux peuples libres… et un vingtième forgé en secret.',
        items: [
          LoreItem('Les trois anneaux des Elfes', 'Forgés sans Sauron, ils préservent la beauté des royaumes elfiques.', where: 'Galadriel, Elrond, Gandalf', color: Color(0xFF80DEEA), visual: LoreVisual.ring),
          LoreItem('Les sept anneaux des Nains', 'Ils attisent la soif d\'or des seigneurs nains.', where: 'Les royaumes nains', color: Color(0xFFFFB74D), visual: LoreVisual.ring),
          LoreItem('Les neuf anneaux des Hommes', 'Ils ont changé neuf rois en Nazgûl, les Spectres de l\'Anneau.', where: 'Les Cavaliers noirs', color: Color(0xFF9E9E9E), visual: LoreVisual.ring),
          LoreItem('L\'Anneau unique', 'Il contient la puissance de Sauron et corrompt tous ceux qui le portent.', where: 'Détruit dans la Montagne du Destin', color: Color(0xFFFFD600), visual: LoreVisual.ring),
        ]),
  ],
);

const _got = SagaLore(
  tagline: "L'hiver vient",
  intro: "Sur le continent de Westeros, les grandes maisons se disputent le Trône de Fer, "
      "pendant qu'au-delà du Mur une menace bien plus ancienne se réveille.",
  accent: Color(0xFF90CAF9),
  sections: [
    LoreSection('Les personnages', Icons.people, characters: [
      LoreCharacter('Daenerys Targaryen', "Dernière héritière des rois dragons, elle veut reprendre le trône de sa famille.", actor: 'Emilia Clarke', color: Color(0xFFB71C1C)),
      LoreCharacter('Jon Snow', "Bâtard de Winterfell devenu Lord Commandant de la Garde de Nuit… au secret de naissance bien gardé.", actor: 'Kit Harington', color: Color(0xFF263238)),
      LoreCharacter('Tyrion Lannister', "Le cadet méprisé des Lannister, le plus fin esprit de Westeros.", actor: 'Peter Dinklage', color: Color(0xFFFFB300)),
      LoreCharacter('Cersei Lannister', "Reine prête à tout pour protéger ses enfants et garder le pouvoir.", actor: 'Lena Headey', color: Color(0xFFC62828)),
      LoreCharacter('Arya Stark', "La cadette rebelle des Stark, devenue tueuse sans visage.", actor: 'Maisie Williams', color: Color(0xFF546E7A)),
      LoreCharacter('Sansa Stark', "Fille aînée de Ned, qui apprend à survivre au jeu du pouvoir.", actor: 'Sophie Turner', color: Color(0xFF5C6BC0)),
      LoreCharacter('Ned Stark', "Seigneur de Winterfell, homme d'honneur dans un monde qui n'en a pas.", actor: 'Sean Bean', color: Color(0xFF455A64)),
      LoreCharacter('Rhaenyra Targaryen', "Princesse héritière dont la succession déclenche la Danse des Dragons, 200 ans plus tôt.", actor: "Emma D'Arcy", color: Color(0xFF880E4F)),
    ]),
    LoreSection('Les grandes maisons', Icons.flag, items: [
      LoreItem('Stark', '« L\'hiver vient » — le loup-garou de Winterfell.', where: 'Le Nord', color: Color(0xFF90A4AE), visual: LoreVisual.emblem),
      LoreItem('Lannister', '« Entendez-moi rugir » — le lion de Castral Roc.', where: "L'Ouest", color: Color(0xFFC62828), visual: LoreVisual.emblem),
      LoreItem('Targaryen', '« Feu et sang » — le dragon à trois têtes.', where: 'Peyredragon', color: Color(0xFF212121), visual: LoreVisual.emblem),
      LoreItem('Baratheon', '« Nôtre est la fureur » — le cerf couronné.', where: "Accalmie, Port-Réal", color: Color(0xFFFBC02D), visual: LoreVisual.emblem),
      LoreItem('Greyjoy', '« Nous ne semons pas » — la seiche des îles de Fer.', where: 'Les îles de Fer', color: Color(0xFF37474F), visual: LoreVisual.emblem),
      LoreItem('Tyrell', '« Croître en puissance » — la rose d\'or.', where: 'Le Bief', color: Color(0xFF388E3C), visual: LoreVisual.emblem),
    ]),
  ],
);

const _bond = SagaLore(
  tagline: 'Mon nom est Bond. James Bond.',
  intro: "Agent 007 du MI6 avec permis de tuer, créé par Ian Fleming. Depuis 1962, six acteurs ont porté "
      "le smoking dans plus de vingt-cinq films.",
  accent: Color(0xFFBDBDBD),
  sections: [
    LoreSection('Les visages de 007', Icons.person, characters: [
      LoreCharacter('Sean Connery', "Le premier Bond, de James Bond 007 contre Dr. No à Les diamants sont éternels.", alias: '1962 – 1971', actor: 'Sean Connery', color: Color(0xFF455A64)),
      LoreCharacter('George Lazenby', "Un seul film, Au service secret de Sa Majesté, où Bond se marie.", alias: '1969', actor: 'George Lazenby', color: Color(0xFF5D4037)),
      LoreCharacter('Roger Moore', "Le Bond le plus élégant et le plus drôle, avec sept films.", alias: '1973 – 1985', actor: 'Roger Moore', color: Color(0xFF1565C0)),
      LoreCharacter('Timothy Dalton', "Un Bond plus sombre et plus fidèle aux romans.", alias: '1987 – 1989', actor: 'Timothy Dalton', color: Color(0xFF424242)),
      LoreCharacter('Pierce Brosnan', "Le retour de Bond dans les années 90, avec GoldenEye.", alias: '1995 – 2002', actor: 'Pierce Brosnan', color: Color(0xFF283593)),
      LoreCharacter('Daniel Craig', "Un Bond plus brutal, dont les cinq films forment une seule histoire, de Casino Royale à Mourir peut attendre.", alias: '2006 – 2021', actor: 'Daniel Craig', color: Color(0xFF212121)),
    ]),
  ],
);

const _xmen = SagaLore(
  tagline: 'Mutants : la prochaine étape de l\'évolution',
  intro: "Les mutants naissent avec un gène X qui s'éveille à l'adolescence. Craints par les humains, ils se divisent "
      "entre le rêve de paix de Charles Xavier et la révolte de son vieil ami Magnéto. Les films suivent deux "
      "générations d'acteurs, des années 1960 jusqu'au futur sombre de Logan.",
  accent: Color(0xFFFFD600),
  sections: [
    LoreSection('Les mutants', Icons.people, characters: [
      LoreCharacter('Professeur X', "Charles Xavier, le plus puissant télépathe au monde, fonde une école pour accueillir les jeunes mutants.",
          alias: 'Charles Xavier', actor: 'Patrick Stewart', color: Color(0xFF1565C0)),
      LoreCharacter('Magnéto', "Erik Lehnsherr, survivant des camps, contrôle le métal. Il ne croit pas à la paix avec les humains.",
          alias: 'Erik Lehnsherr', actor: 'Michael Fassbender', color: Color(0xFF8E24AA)),
      LoreCharacter('Wolverine', "Logan, aux griffes et squelette d'adamantium, guérit de toutes ses blessures et a vécu plus de 150 ans.",
          alias: 'Logan', actor: 'Hugh Jackman', color: Color(0xFFFBC02D)),
      LoreCharacter('Mystique', "Raven peut prendre l'apparence de n'importe qui. Sœur adoptive de Charles, elle hésite entre les deux camps.",
          alias: 'Raven Darkhölme', actor: 'Jennifer Lawrence', color: Color(0xFF1E88E5)),
      LoreCharacter('Jean Grey', "Télépathe et télékinésiste, elle abrite la Force du Phénix, une puissance cosmique incontrôlable.",
          alias: 'Phénix', actor: 'Sophie Turner', color: Color(0xFFD84315)),
      LoreCharacter('Cyclope', "Scott Summers projette des rafales optiques ; il dirige les X-Men sur le terrain.",
          alias: 'Scott Summers', actor: 'James Marsden', color: Color(0xFFC62828)),
      LoreCharacter('Tornade', "Ororo Munroe commande la météo : foudre, vent et tempêtes.",
          alias: 'Ororo Munroe', actor: 'Halle Berry', color: Color(0xFF90A4AE)),
      LoreCharacter('Malicia', "Elle absorbe les pouvoirs et la vie de ceux qu'elle touche, et ne peut toucher personne.",
          alias: 'Marie', actor: 'Anna Paquin', color: Color(0xFF2E7D32)),
      LoreCharacter('Le Fauve', "Hank McCoy, scientifique brillant au corps de bête bleue.",
          alias: 'Hank McCoy', actor: 'Nicholas Hoult', color: Color(0xFF283593)),
      LoreCharacter('Deadpool', "Mercenaire immortel et bavard qui sait qu'il est dans un film.",
          alias: 'Wade Wilson', actor: 'Ryan Reynolds', color: Color(0xFFB71C1C)),
    ]),
    LoreSection('Les deux camps', Icons.compare_arrows, items: [
      LoreItem('Les X-Men', "Formés à l'Institut Xavier, ils protègent un monde qui les craint.",
          where: 'Professeur X, Cyclope, Tornade, Jean Grey', color: Color(0xFFFFD600), visual: LoreVisual.emblem),
      LoreItem('La Confrérie des mutants', 'Menée par Magnéto, elle veut imposer la supériorité des mutants.',
          where: 'Magnéto, Mystique, Dents-de-Sabre', color: Color(0xFF8E24AA), visual: LoreVisual.emblem),
    ]),
    LoreSection('Les éléments clés', Icons.auto_awesome, items: [
      LoreItem('Cerebro', "Machine qui amplifie la télépathie de Xavier pour localiser chaque mutant sur Terre.",
          where: "Sous l'Institut Xavier", color: Color(0xFF42A5F5)),
      LoreItem("L'adamantium", "Métal indestructible greffé sur le squelette de Wolverine par le programme Arme X.",
          where: 'X-Men Origins : Wolverine', color: Color(0xFFB0BEC5), visual: LoreVisual.saber),
      LoreItem('La Force du Phénix', "Entité cosmique de feu et de renaissance qui s'empare de Jean Grey.",
          where: "X-Men : L'Affrontement final, Dark Phoenix", color: Color(0xFFFF6D00)),
      LoreItem('Les Sentinelles', "Robots géants créés pour chasser les mutants, au cœur du futur apocalyptique.",
          where: 'X-Men : Days of Future Past', color: Color(0xFF7E57C2), visual: LoreVisual.emblem),
    ]),
  ],
);

const Map<String, SagaLore> _all = {
  'X-Men': _xmen,
  'Marvel': _marvel,
  'Marvel|tv': _marvel,
  'Harry Potter': _harryPotter,
  'Star Wars': _starWars,
  'La Terre du Milieu': _middleEarth,
  'Le Seigneur des anneaux|tv': _middleEarth,
  'Game of Thrones|tv': _got,
  'James Bond': _bond,
};
