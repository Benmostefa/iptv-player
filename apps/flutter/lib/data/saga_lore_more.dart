import 'package:another_iptv_player/data/saga_lore.dart';
import 'package:flutter/material.dart';

/// Pages « Univers » supplémentaires.
const Map<String, SagaLore> moreSagaLore = {
  'DC Univers': _dc,
  'DC|tv': _dc,
  'Jurassic Park': _jurassic,
  'Fast & Furious': _fast,
  'Pirates des Caraïbes': _pirates,
  'Indiana Jones': _indy,
  'Matrix': _matrix,
  'Mission: Impossible': _mi,
  'Hunger Games': _hunger,
  'Retour vers le futur': _bttf,
  'Dune': _dune,
};

const _dc = SagaLore(
  tagline: 'Les dieux parmi les hommes',
  intro: "Depuis Man of Steel, l'univers DC suit l'arrivée de Superman sur Terre, la naissance de la Justice League "
      "et une galerie de héros et d'anti-héros, jusqu'à la nouvelle ère DC Studios.",
  accent: Color(0xFF0476F2),
  sections: [
    LoreSection('Les héros', Icons.shield, characters: [
      LoreCharacter('Superman', "Dernier fils de Krypton, élevé au Kansas sous le nom de Clark Kent. Le plus puissant des héros.",
          alias: 'Clark Kent', actor: 'Henry Cavill', color: Color(0xFF1565C0)),
      LoreCharacter('Batman', "Milliardaire de Gotham devenu justicier après le meurtre de ses parents. Fondateur de la Justice League.",
          alias: 'Bruce Wayne', actor: 'Ben Affleck', color: Color(0xFF263238)),
      LoreCharacter('Wonder Woman', "Princesse amazone de Themyscira, guerrière immortelle venue aider l'humanité.",
          alias: 'Diana Prince', actor: 'Gal Gadot', color: Color(0xFFB8860B)),
      LoreCharacter('Aquaman', "Fils d'une reine atlante et d'un gardien de phare, roi des océans.",
          alias: 'Arthur Curry', actor: 'Jason Momoa', color: Color(0xFF00695C)),
      LoreCharacter('Flash', "L'homme le plus rapide du monde, capable de courir à travers le temps.",
          alias: 'Barry Allen', actor: 'Ezra Miller', color: Color(0xFFC62828)),
      LoreCharacter('Cyborg', "Étudiant sauvé par une Boîte Mère, mi-homme mi-machine.",
          alias: 'Victor Stone', actor: 'Ray Fisher', color: Color(0xFF546E7A)),
      LoreCharacter('Shazam', "Un adolescent qui devient un super-héros adulte en prononçant un seul mot.",
          alias: 'Billy Batson', actor: 'Zachary Levi', color: Color(0xFFD32F2F)),
      LoreCharacter('Harley Quinn', "Psychiatre devenue la compagne du Joker, puis électron libre de la Suicide Squad.",
          alias: 'Harleen Quinzel', actor: 'Margot Robbie', color: Color(0xFFAD1457)),
    ]),
    LoreSection('Équipes et objets', Icons.auto_awesome, items: [
      LoreItem('La Justice League', "L'alliance des plus grands héros face aux menaces venues de l'espace.",
          where: 'Justice League, Zack Snyder\'s Justice League', color: Color(0xFF0476F2), visual: LoreVisual.emblem),
      LoreItem('La Suicide Squad', "Des criminels envoyés en mission suicide par le gouvernement en échange d'une remise de peine.",
          where: 'Suicide Squad, The Suicide Squad', color: Color(0xFF6A1B9A), visual: LoreVisual.emblem),
      LoreItem('La kryptonite', "Minerai de Krypton, seule chose capable d'affaiblir Superman.",
          where: 'Batman v Superman', color: Color(0xFF00E676)),
      LoreItem('Le lasso de vérité', "Arme de Wonder Woman : celui qu'il enserre ne peut que dire la vérité.",
          where: 'Wonder Woman', color: Color(0xFFFFD54F), visual: LoreVisual.ring),
      LoreItem('Les Boîtes Mères', "Trois machines capables de transformer un monde entier, convoitées par Steppenwolf.",
          where: 'Justice League', color: Color(0xFF90A4AE)),
    ]),
  ],
);

const _jurassic = SagaLore(
  tagline: 'La vie trouve toujours un chemin',
  intro: "Le milliardaire John Hammond ressuscite les dinosaures grâce à de l'ADN conservé dans l'ambre. "
      "Son parc tourne au cauchemar, et trente ans plus tard, les dinosaures vivent parmi les hommes.",
  accent: Color(0xFFFFC107),
  sections: [
    LoreSection('Les personnages', Icons.people, characters: [
      LoreCharacter('Alan Grant', "Paléontologue qui n'aime pas les enfants… jusqu'à devoir en sauver deux sur Isla Nublar.",
          actor: 'Sam Neill', color: Color(0xFF6D4C41)),
      LoreCharacter('Ellie Sattler', "Paléobotaniste courageuse, toujours la première à foncer.",
          actor: 'Laura Dern', color: Color(0xFF2E7D32)),
      LoreCharacter('Ian Malcolm', "Mathématicien de la théorie du chaos, qui avait tout prédit.",
          actor: 'Jeff Goldblum', color: Color(0xFF212121)),
      LoreCharacter('John Hammond', "Créateur du parc, qui « n'a reculé devant aucune dépense ».",
          actor: 'Richard Attenborough', color: Color(0xFFBDBDBD)),
      LoreCharacter('Owen Grady', "Ancien militaire devenu dresseur de vélociraptors, lié à Blue.",
          actor: 'Chris Pratt', color: Color(0xFF795548)),
      LoreCharacter('Claire Dearing', "Directrice de Jurassic World devenue défenseuse des dinosaures.",
          actor: 'Bryce Dallas Howard', color: Color(0xFFEF6C00)),
      LoreCharacter('Zora Bennett', "Experte en opérations secrètes envoyée récupérer l'ADN de dinosaures géants.",
          actor: 'Scarlett Johansson', color: Color(0xFF00897B)),
    ]),
    LoreSection('Les dinosaures', Icons.pets, items: [
      LoreItem('Tyrannosaure', 'La reine du parc, toujours là pour sauver la mise au dernier moment.',
          where: 'Toute la saga', color: Color(0xFFC62828), visual: LoreVisual.emblem),
      LoreItem('Vélociraptors', 'Chasseurs intelligents qui ouvrent les portes. Blue est la plus célèbre.',
          where: 'Jurassic Park, Jurassic World', color: Color(0xFF1565C0), visual: LoreVisual.emblem),
      LoreItem('Indominus Rex', 'Hybride créé en laboratoire pour attirer le public… et incontrôlable.',
          where: 'Jurassic World', color: Color(0xFFECEFF1), visual: LoreVisual.emblem),
      LoreItem('Mosasaure', 'Reptile marin géant, star du bassin de Jurassic World.',
          where: 'Jurassic World', color: Color(0xFF0277BD), visual: LoreVisual.emblem),
      LoreItem('Spinosaure', 'Le prédateur qui affronte le T-Rex dans Jurassic Park III.',
          where: 'Jurassic Park III, Renaissance', color: Color(0xFF6D4C41), visual: LoreVisual.emblem),
    ]),
    LoreSection('Les lieux', Icons.place, items: [
      LoreItem('Isla Nublar', "L'île du parc original, puis de Jurassic World, détruite par un volcan.",
          where: 'Jurassic Park, Jurassic World', color: Color(0xFF2E7D32), visual: LoreVisual.emblem),
      LoreItem('Isla Sorna', "Le « Site B », où les dinosaures étaient élevés en secret.",
          where: 'Le Monde perdu, Jurassic Park III', color: Color(0xFF558B2F), visual: LoreVisual.emblem),
    ]),
  ],
);

const _fast = SagaLore(
  tagline: 'La famille avant tout',
  intro: "D'abord des courses de rue à Los Angeles, puis des braquages et des missions secrètes à travers le monde : "
      "Dominic Toretto et sa « famille » ne lâchent jamais rien.",
  accent: Color(0xFFFF6D00),
  sections: [
    LoreSection('La famille', Icons.people, characters: [
      LoreCharacter('Dominic Toretto', "Roi des courses de rue de Los Angeles, chef de la famille.",
          actor: 'Vin Diesel', color: Color(0xFF424242)),
      LoreCharacter("Brian O'Conner", "Policier infiltré devenu le frère de cœur de Dom.",
          actor: 'Paul Walker', color: Color(0xFF1565C0)),
      LoreCharacter('Letty Ortiz', "Pilote hors pair et grand amour de Dom.",
          actor: 'Michelle Rodriguez', color: Color(0xFFB71C1C)),
      LoreCharacter('Mia Toretto', "Sœur de Dom, épouse de Brian.",
          actor: 'Jordana Brewster', color: Color(0xFF6A1B9A)),
      LoreCharacter('Roman Pearce', "Ami d'enfance de Brian, le comique de la bande.",
          actor: 'Tyrese Gibson', color: Color(0xFFF9A825)),
      LoreCharacter('Tej Parker', "Le génie de la technique et de l'informatique.",
          actor: 'Ludacris', color: Color(0xFF00897B)),
      LoreCharacter('Luke Hobbs', "Agent fédéral coriace, d'abord ennemi puis allié.",
          actor: 'Dwayne Johnson', color: Color(0xFF5D4037)),
      LoreCharacter('Deckard Shaw', "Ancien agent des forces spéciales britanniques, ennemi devenu allié.",
          actor: 'Jason Statham', color: Color(0xFF37474F)),
    ]),
    LoreSection('Les voitures', Icons.directions_car, items: [
      LoreItem('Dodge Charger 1970', 'La voiture de Dom, héritée de son père.',
          where: 'Toute la saga', color: Color(0xFF212121), visual: LoreVisual.emblem),
      LoreItem('Nissan Skyline GT-R', 'La voiture fétiche de Brian.',
          where: '2 Fast 2 Furious, Fast & Furious 4', color: Color(0xFF1E88E5), visual: LoreVisual.emblem),
      LoreItem('Le NOS', "Le protoxyde d'azote qui donne le coup de boost final.",
          where: 'Toute la saga', color: Color(0xFF29B6F6)),
    ]),
  ],
);

const _pirates = SagaLore(
  tagline: 'Yo-ho, yo-ho, une vie de pirate',
  intro: "Dans les Caraïbes du XVIIIe siècle, le capitaine Jack Sparrow court après son navire, la liberté et les trésors "
      "maudits, entre fantômes, sirènes et la Compagnie des Indes.",
  accent: Color(0xFFB8860B),
  sections: [
    LoreSection('Les personnages', Icons.people, characters: [
      LoreCharacter('Jack Sparrow', "Capitaine (il insiste) du Black Pearl, rusé, imprévisible et toujours en fuite.",
          actor: 'Johnny Depp', color: Color(0xFF8D6E63)),
      LoreCharacter('Will Turner', "Forgeron devenu pirate, puis capitaine du Hollandais volant.",
          actor: 'Orlando Bloom', color: Color(0xFF455A64)),
      LoreCharacter('Elizabeth Swann', "Fille du gouverneur devenue reine des pirates.",
          actor: 'Keira Knightley', color: Color(0xFFAD1457)),
      LoreCharacter('Hector Barbossa', "Ancien second de Jack qui lui a volé le Black Pearl.",
          actor: 'Geoffrey Rush', color: Color(0xFF5D4037)),
      LoreCharacter('Davy Jones', "Capitaine maudit du Hollandais volant, au visage de pieuvre.",
          actor: 'Bill Nighy', color: Color(0xFF00695C)),
      LoreCharacter('Barbe Noire', "Le pirate le plus redouté, maître du Queen Anne's Revenge.",
          actor: 'Ian McShane', color: Color(0xFF212121)),
      LoreCharacter('Armando Salazar', "Chasseur de pirates revenu d'entre les morts pour se venger de Jack.",
          actor: 'Javier Bardem', color: Color(0xFF607D8B)),
    ]),
    LoreSection('Navires et trésors', Icons.sailing, items: [
      LoreItem('Le Black Pearl', 'Le navire aux voiles noires, le plus rapide des Caraïbes.',
          where: 'Toute la saga', color: Color(0xFF263238), visual: LoreVisual.emblem),
      LoreItem('Le Hollandais volant', "Navire fantôme qui recueille les âmes des marins morts en mer.",
          where: 'Le Secret du coffre maudit, Jusqu\'au bout du monde', color: Color(0xFF00695C), visual: LoreVisual.emblem),
      LoreItem("L'or aztèque", 'Pièces maudites qui changent les pirates de Barbossa en squelettes au clair de lune.',
          where: 'La Malédiction du Black Pearl', color: Color(0xFFFFB300)),
      LoreItem('Le compas de Jack', "Il n'indique pas le nord, mais ce que l'on désire le plus.",
          where: 'Toute la saga', color: Color(0xFF8D6E63), visual: LoreVisual.ring),
      LoreItem('Le Trident de Poséidon', 'Il donne le pouvoir sur les mers et brise toutes les malédictions.',
          where: 'La Vengeance de Salazar', color: Color(0xFF26C6DA), visual: LoreVisual.saber),
    ]),
  ],
);

const _indy = SagaLore(
  tagline: "L'aventurier au chapeau et au fouet",
  intro: "Professeur d'archéologie le jour, aventurier le reste du temps : Indiana Jones parcourt le monde pour "
      "sauver des reliques légendaires avant qu'elles ne tombent entre de mauvaises mains.",
  accent: Color(0xFFB8860B),
  sections: [
    LoreSection('Les personnages', Icons.people, characters: [
      LoreCharacter('Indiana Jones', "Archéologue qui déteste les serpents, toujours armé de son fouet.",
          alias: 'Henry Jones Jr.', actor: 'Harrison Ford', color: Color(0xFF6D4C41)),
      LoreCharacter('Marion Ravenwood', "Aventurière au caractère bien trempé et grand amour d'Indy.",
          actor: 'Karen Allen', color: Color(0xFFAD1457)),
      LoreCharacter('Henry Jones Sr.', "Le père d'Indy, spécialiste du Graal.",
          actor: 'Sean Connery', color: Color(0xFF455A64)),
      LoreCharacter('Demi-Lune', "Jeune garçon de Shanghai, fidèle compagnon d'Indy.",
          alias: 'Short Round', actor: 'Ke Huy Quan', color: Color(0xFFF9A825)),
      LoreCharacter('Sallah', "Ami égyptien d'Indy, toujours prêt à l'aider.",
          actor: 'John Rhys-Davies', color: Color(0xFF8D6E63)),
      LoreCharacter('Helena Shaw', "Filleule d'Indy, aventurière et arnaqueuse.",
          actor: 'Phoebe Waller-Bridge', color: Color(0xFF00897B)),
    ]),
    LoreSection('Les reliques', Icons.museum, items: [
      LoreItem("L'Arche d'alliance", 'Le coffre sacré qui contient les Tables de la Loi.',
          where: "Les Aventuriers de l'arche perdue", color: Color(0xFFFFD54F), visual: LoreVisual.emblem),
      LoreItem('Les pierres de Sankara', 'Pierres sacrées volées à un village indien.',
          where: 'Le Temple maudit', color: Color(0xFFFF8A65)),
      LoreItem('Le Saint Graal', 'La coupe du Christ, qui offre la vie éternelle.',
          where: 'La Dernière Croisade', color: Color(0xFFBCAAA4), visual: LoreVisual.ring),
      LoreItem('Le crâne de cristal', "Crâne extraterrestre d'une cité perdue d'Amazonie.",
          where: 'Le Royaume du crâne de cristal', color: Color(0xFF80DEEA)),
      LoreItem("Le cadran d'Archimède", 'Mécanisme antique capable de repérer des failles dans le temps.',
          where: 'Le Cadran de la destinée', color: Color(0xFFB0BEC5), visual: LoreVisual.ring),
    ]),
  ],
);

const _matrix = SagaLore(
  tagline: 'Pilule rouge ou pilule bleue ?',
  intro: "Le monde que nous connaissons est une simulation créée par des machines pour exploiter les humains. "
      "Neo découvre la vérité et devient l'Élu qui peut libérer l'humanité.",
  accent: Color(0xFF00E676),
  sections: [
    LoreSection('Les personnages', Icons.people, characters: [
      LoreCharacter('Neo', "Pirate informatique qui découvre qu'il est l'Élu.",
          alias: 'Thomas Anderson', actor: 'Keanu Reeves', color: Color(0xFF212121)),
      LoreCharacter('Trinity', "Hackeuse légendaire et grand amour de Neo.",
          actor: 'Carrie-Anne Moss', color: Color(0xFF263238)),
      LoreCharacter('Morpheus', "Capitaine du Nebuchadnezzar, qui croit en l'Élu.",
          actor: 'Laurence Fishburne', color: Color(0xFF4E342E)),
      LoreCharacter('Agent Smith', "Programme chargé de protéger la Matrice, devenu un virus incontrôlable.",
          actor: 'Hugo Weaving', color: Color(0xFF1B5E20)),
      LoreCharacter("L'Oracle", "Programme qui guide les humains et prédit l'avenir… en faisant des cookies.",
          actor: 'Gloria Foster', color: Color(0xFF6A1B9A)),
      LoreCharacter('Niobe', "Capitaine et pilote hors pair, alliée de Morpheus.",
          actor: 'Jada Pinkett Smith', color: Color(0xFF00695C)),
    ]),
    LoreSection("Les clés de l'histoire", Icons.memory, items: [
      LoreItem('La pilule rouge', 'Elle réveille dans le monde réel et révèle la vérité.',
          where: 'Matrix', color: Color(0xFFFF1744)),
      LoreItem('La pilule bleue', "Elle fait tout oublier et renvoie dans l'illusion.",
          where: 'Matrix', color: Color(0xFF2979FF)),
      LoreItem('Sion', 'La dernière ville des humains libres, cachée près du noyau de la Terre.',
          where: 'Matrix Reloaded, Revolutions', color: Color(0xFFFF8F00), visual: LoreVisual.emblem),
      LoreItem('Le Nebuchadnezzar', 'Le vaisseau de Morpheus, qui pirate la Matrice.',
          where: 'Matrix', color: Color(0xFF78909C), visual: LoreVisual.emblem),
    ]),
  ],
);

const _mi = SagaLore(
  tagline: 'Votre mission, si vous l\'acceptez…',
  intro: "Ethan Hunt et son équipe de l'IMF accomplissent des missions impossibles à travers le monde, "
      "souvent désavoués par leur propre gouvernement.",
  accent: Color(0xFFD32F2F),
  sections: [
    LoreSection("L'équipe", Icons.people, characters: [
      LoreCharacter('Ethan Hunt', "Agent d'élite de l'IMF, prêt à tout, même aux cascades les plus folles.",
          actor: 'Tom Cruise', color: Color(0xFF212121)),
      LoreCharacter('Luther Stickell', "Génie de l'informatique et ami le plus fidèle d'Ethan.",
          actor: 'Ving Rhames', color: Color(0xFF4E342E)),
      LoreCharacter('Benji Dunn', "Technicien devenu agent de terrain, l'humour de l'équipe.",
          actor: 'Simon Pegg', color: Color(0xFF1565C0)),
      LoreCharacter('Ilsa Faust', "Agente britannique au double jeu, alliée d'Ethan.",
          actor: 'Rebecca Ferguson', color: Color(0xFF6A1B9A)),
      LoreCharacter('Grace', "Voleuse de génie qui rejoint l'équipe.",
          actor: 'Hayley Atwell', color: Color(0xFFAD1457)),
      LoreCharacter('Solomon Lane', "Chef du Syndicat, l'ennemi le plus dangereux d'Ethan.",
          actor: 'Sean Harris', color: Color(0xFF455A64)),
    ]),
    LoreSection('À savoir', Icons.lightbulb, items: [
      LoreItem("L'IMF", "Impossible Mission Force : l'agence secrète d'Ethan.",
          where: 'Toute la saga', color: Color(0xFFD32F2F), visual: LoreVisual.emblem),
      LoreItem('Les masques', 'Des masques ultra-réalistes pour prendre le visage de n\'importe qui.',
          where: 'Toute la saga', color: Color(0xFFBCAAA4), visual: LoreVisual.emblem),
      LoreItem("L'Entité", 'Une intelligence artificielle incontrôlable qui menace le monde.',
          where: 'Dead Reckoning, The Final Reckoning', color: Color(0xFF00E5FF)),
    ]),
  ],
);

const _hunger = SagaLore(
  tagline: 'Puisse le sort vous être favorable',
  intro: "Dans le pays de Panem, le Capitole oblige chaque district à envoyer deux jeunes se battre à mort dans une arène "
      "télévisée. Katniss Everdeen se porte volontaire à la place de sa sœur et devient le symbole de la révolte.",
  accent: Color(0xFFFF6F00),
  sections: [
    LoreSection('Les personnages', Icons.people, characters: [
      LoreCharacter('Katniss Everdeen', "Archère du District 12, devenue le « Geai moqueur » de la révolution.",
          actor: 'Jennifer Lawrence', color: Color(0xFFBF360C)),
      LoreCharacter('Peeta Mellark', "Fils du boulanger, tribut aux côtés de Katniss.",
          actor: 'Josh Hutcherson', color: Color(0xFF8D6E63)),
      LoreCharacter('Gale Hawthorne', "Ami d'enfance de Katniss et compagnon de chasse.",
          actor: 'Liam Hemsworth', color: Color(0xFF455A64)),
      LoreCharacter('Haymitch Abernathy', "Ancien vainqueur des Jeux, mentor bougon de Katniss et Peeta.",
          actor: 'Woody Harrelson', color: Color(0xFF6D4C41)),
      LoreCharacter('Effie Trinket', "Hôtesse excentrique du Capitole.",
          actor: 'Elizabeth Banks', color: Color(0xFFEC407A)),
      LoreCharacter('Président Snow', "Dirigeant cruel de Panem, qui veut écraser la révolte.",
          alias: 'Coriolanus Snow', actor: 'Donald Sutherland', color: Color(0xFFECEFF1)),
      LoreCharacter('Coriolanus jeune', "Le futur président, mentor des 10es Hunger Games.",
          actor: 'Tom Blyth', color: Color(0xFFB0BEC5)),
    ]),
    LoreSection('Panem', Icons.map, items: [
      LoreItem('Le Capitole', 'La capitale riche et extravagante qui domine les districts.',
          where: 'Toute la saga', color: Color(0xFFAB47BC), visual: LoreVisual.emblem),
      LoreItem('Les 12 districts', "Chacun a sa spécialité : le District 12, celui de Katniss, produit le charbon.",
          where: 'Toute la saga', color: Color(0xFF616161), visual: LoreVisual.emblem),
      LoreItem('Le Geai moqueur', "L'oiseau devenu symbole de l'espoir et de la rébellion.",
          where: 'Toute la saga', color: Color(0xFFFFB300), visual: LoreVisual.ring),
    ]),
  ],
);

const _bttf = SagaLore(
  tagline: '88 miles à l\'heure !',
  intro: "Marty McFly, lycéen de 1985, voyage dans le temps grâce à la DeLorean de son ami Doc Brown. "
      "Il doit réparer le passé, sauver l'avenir… et faire en sorte que ses parents tombent amoureux.",
  accent: Color(0xFFFF6D00),
  sections: [
    LoreSection('Les personnages', Icons.people, characters: [
      LoreCharacter('Marty McFly', "Lycéen et guitariste, qui ne supporte pas qu'on le traite de mauviette.",
          actor: 'Michael J. Fox', color: Color(0xFFD84315)),
      LoreCharacter('Doc Brown', "Savant génial et excentrique, inventeur de la machine à voyager dans le temps.",
          alias: 'Emmett Brown', actor: 'Christopher Lloyd', color: Color(0xFFECEFF1)),
      LoreCharacter('Lorraine Baines', "La mère de Marty, qui tombe amoureuse de lui en 1955.",
          actor: 'Lea Thompson', color: Color(0xFFEC407A)),
      LoreCharacter('George McFly', "Le père de Marty, timide et souffre-douleur.",
          actor: 'Crispin Glover', color: Color(0xFF8D6E63)),
      LoreCharacter('Biff Tannen', "La brute de Hill Valley, dans toutes les époques.",
          actor: 'Thomas F. Wilson', color: Color(0xFF37474F)),
    ]),
    LoreSection('Les clés du voyage', Icons.bolt, items: [
      LoreItem('La DeLorean', 'La voiture transformée en machine à remonter le temps.',
          where: 'Toute la trilogie', color: Color(0xFFB0BEC5), visual: LoreVisual.emblem),
      LoreItem('Le convecteur temporel', "Il rend le voyage possible… avec 1,21 gigowatts d'énergie.",
          where: 'Toute la trilogie', color: Color(0xFFFFEA00)),
      LoreItem("L'almanach des sports", 'Le livre des résultats sportifs qui fait de Biff un milliardaire.',
          where: 'Retour vers le futur II', color: Color(0xFFEF5350), visual: LoreVisual.emblem),
      LoreItem('Les époques', '1985, 1955, 2015 et le Far West de 1885.',
          where: 'Toute la trilogie', color: Color(0xFF42A5F5), visual: LoreVisual.emblem),
    ]),
  ],
);

const _dune = SagaLore(
  tagline: 'Celui qui contrôle l\'Épice contrôle l\'univers',
  intro: "Sur la planète désertique Arrakis, seule source de l'Épice, la maison Atréides est trahie par les Harkonnen. "
      "Le jeune Paul rejoint les Fremen du désert et devient leur messie.",
  accent: Color(0xFFFFB300),
  sections: [
    LoreSection('Les personnages', Icons.people, characters: [
      LoreCharacter('Paul Atréides', "Héritier de la maison Atréides, devenu le chef des Fremen, Muad'Dib.",
          actor: 'Timothée Chalamet', color: Color(0xFF5D4037)),
      LoreCharacter('Chani', "Guerrière fremen et grand amour de Paul.",
          actor: 'Zendaya', color: Color(0xFF1565C0)),
      LoreCharacter('Dame Jessica', "Mère de Paul, membre de l'ordre mystérieux des Bene Gesserit.",
          actor: 'Rebecca Ferguson', color: Color(0xFF6A1B9A)),
      LoreCharacter('Duc Leto Atréides', "Père de Paul, souverain juste trahi par l'Empereur.",
          actor: 'Oscar Isaac', color: Color(0xFF2E7D32)),
      LoreCharacter('Stilgar', "Chef fremen convaincu que Paul est l'élu de la prophétie.",
          actor: 'Javier Bardem', color: Color(0xFF8D6E63)),
      LoreCharacter('Baron Harkonnen', "Ennemi juré des Atréides, cruel et calculateur.",
          alias: 'Vladimir Harkonnen', actor: 'Stellan Skarsgård', color: Color(0xFF212121)),
      LoreCharacter('Feyd-Rautha', "Neveu psychopathe du Baron, héritier des Harkonnen.",
          actor: 'Austin Butler', color: Color(0xFF424242)),
    ]),
    LoreSection("L'univers d'Arrakis", Icons.landscape, items: [
      LoreItem("L'Épice", 'Substance qui prolonge la vie, élargit la conscience et permet de voyager entre les étoiles.',
          where: 'Arrakis', color: Color(0xFFFF8F00)),
      LoreItem('Les vers des sables', "Créatures géantes du désert, que les Fremen savent chevaucher.",
          where: 'Arrakis', color: Color(0xFFD7CCC8), visual: LoreVisual.emblem),
      LoreItem('Les Fremen', "Le peuple du désert, qui survit grâce aux distilles qui recyclent l'eau.",
          where: 'Arrakis', color: Color(0xFF1E88E5), visual: LoreVisual.emblem),
      LoreItem('Les Bene Gesserit', "Ordre de femmes qui manipulent les lignées depuis des siècles.",
          where: 'Toute la saga', color: Color(0xFF424242), visual: LoreVisual.emblem),
    ]),
  ],
);
