/// The pixel art, one character per pixel. The palette is in
/// generate_sprites.dart; '.' is transparent.
library;

import 'package:kolko_yosh/ui/scene/scene_layout.dart';

const _blank = '................';

List<String> _blanks(int n) => List.filled(n, _blank);

/// Shifts every row [dx] pixels right (left if negative), keeping the width.
List<String> _shift(List<String> rows, int dx) => [
  for (final row in rows)
    dx >= 0
        ? ('.' * dx) + row.substring(0, row.length - dx)
        : row.substring(-dx) + ('.' * -dx),
];

// The guy, facing right. Frames are stacked from parts: head, torso, legs.

const _head = [
  '.....kkkkkk.....',
  '....khhhhhhk....',
  '...khhHHhhhhk...',
  '...khhhhhhhhk...',
  '...khhhsssssk...',
  '...khhSsssksk...',
  '...khhSsssssk...',
  '...khsssssSsk...',
  '....kSssssssk...',
  '.....kkkkkkk....',
];

const _torsoStand = [
  '....kbbbbbck....',
  '....kbbBbbck....',
  '....kbbBbbck....',
  '....kbbBbbck....',
  '....kppspppk....',
];

const _torsoArmBack = [
  '....kbbbbbck....',
  '....kbbBbbck....',
  '....kbBbbbck....',
  '...skBbbbbck....',
  '....kppppppk....',
];

const _torsoArmForward = [
  '....kbbbbbck....',
  '....kbbbBbck....',
  '....kbbbbBck....',
  '....kbbbbbBsk...',
  '....kppppppk....',
];

const _torsoReach = [
  '....kbbbbbck....',
  '....kbbbbbckkkky',
  '....kbbbbBBBBssy',
  '....kbbbbbckkkky',
  '....kppppppk....',
];

const _torsoPunch = [
  '....kbbbbbck....',
  '....kbbbbbckkkkk',
  '....kbbbbBBBBBss',
  '....kbbbbbckkkkk',
  '....kppppppk....',
];

const _legsStand = [
  '....kppppppk....',
  '.....kppppk.....',
  '.....kppppk.....',
  '.....kppppk.....',
  '.....kooooook...',
  '.....kkkkkkkk...',
];

// Near leg forward; the far leg is the darker one.
const _legsStrideA = [
  '....kppppppk....',
  '...kPPPkkpppk...',
  '..kPPPk..kpppk..',
  '..kPPk....kppk..',
  '.kooook...kooook',
  '.kkkkkk...kkkkkk',
];

const _legsStrideB = [
  '....kppppppk....',
  '...kpppkkPPPk...',
  '..kpppk..kPPPk..',
  '..kppk....kPPk..',
  '.kooook...kooook',
  '.kkkkkk...kkkkkk',
];

// Seated at the desk: arms forward on the keyboard, knees under the desk.
const _typeArmsLow = [
  '....kbbbbbck....',
  '....kbbbbbckkkk.',
  '....kbbbbBBBBBss',
  '....kbbbbbckkkkk',
];

const _typeArmsHigh = [
  '....kbbbbbckkkk.',
  '....kbbbbBBBBBss',
  '....kbbbbbckkkkk',
  '....kbbbbbck....',
];

const _lap = [
  '....kppppppppk..',
  '....kkkkkkpppk..',
  '.........kpppk..',
  '.........koooook',
  '.........kkkkkkk',
];

// Leaning back with feet up on the desk: arms crossed, then sipping coffee.
final _relaxArmsCrossed = [
  ..._blanks(5),
  '....kkkkkk......',
  '...khhhhhhk.....',
  '..khhHHhhhhk....',
  '..khhhhhhhhk....',
  '..khhhsssssk....',
  '..khhSsssksk....',
  '..khhSsssssk....',
  '..khsssssSsk....',
  '...kSssssssk....',
  '....kkkkkkk..kk.',
  '...kbbbbbbk.kook',
  '...kbBBBBbk.kook',
  '...kbBBBBbkkpkkk',
  '...kbbbbbbkpppk.',
  '...kppppppppppk.',
  '....kkkkkkkkkk..',
  ..._blanks(3),
];

final _relaxSipping = [
  ..._blanks(5),
  '....kkkkkk......',
  '...khhhhhhk.....',
  '..khhHHhhhhk....',
  '..khhhhhhhhk....',
  '..khhhsssssk....',
  '..khhSsssksk....',
  '..khhSssskkkk...',
  '..khssssskwrk...',
  '...kSsssskwrk...',
  '....kkkkkkkkkkk.',
  '...kbbbbbss.kook',
  '...kbbbbBBk.kook',
  '...kbbbbbbkkpkkk',
  '...kbbbbbbkpppk.',
  '...kppppppppppk.',
  '....kkkkkkkkkk..',
  ..._blanks(3),
];

final Map<GuyFrame, List<String>> guyArt = {
  GuyFrame.stand: [..._blanks(3), ..._head, ..._torsoStand, ..._legsStand],
  GuyFrame.walkA: [..._blanks(3), ..._head, ..._torsoArmBack, ..._legsStrideA],
  GuyFrame.walkB: [
    ..._blanks(3),
    ..._head,
    ..._torsoArmForward,
    ..._legsStrideB,
  ],
  GuyFrame.reach: [..._blanks(3), ..._head, ..._torsoReach, ..._legsStand],
  GuyFrame.punch: [
    ..._blanks(3),
    ..._shift(_head, 1),
    ..._torsoPunch,
    ..._legsStand,
  ],
  GuyFrame.type1: [..._blanks(5), ..._head, ..._typeArmsLow, ..._lap],
  GuyFrame.type2: [..._blanks(5), ..._head, ..._typeArmsHigh, ..._lap],
  GuyFrame.relax1: _relaxArmsCrossed,
  GuyFrame.relax2: _relaxSipping,
};

// Effects, 16x16 each.

final Map<FxFrame, List<String>> fxArt = {
  FxFrame.spark: [
    '................',
    '.......y........',
    '.......y........',
    '...y...w...y....',
    '....y..w..y.....',
    '.....yywyy......',
    '.yyywwwwwwwyyy..',
    '.....yywyy......',
    '....y..w..y.....',
    '...y...w...y....',
    '.......y........',
    '.......y........',
    ..._blanks(4),
  ],
  FxFrame.sweat1: [
    ..._blanks(2),
    '.........w......',
    '.........d......',
    '..w.....dD....w.',
    '..d...........d.',
    '.dD..........dD.',
    ..._blanks(9),
  ],
  FxFrame.sweat2: [
    ..._blanks(1),
    '.........w......',
    '.........d......',
    '........dD......',
    '.w.............w',
    '.d.............d',
    'dD............dD',
    ..._blanks(9),
  ],
  FxFrame.fire1: [
    ..._blanks(2),
    '.......r........',
    '......rr.....r..',
    '..r...rOr...rr..',
    '..rr.rrOr..rOr..',
    '.rOr.rOOrr.rOr..',
    '.rOrrrOyOr.rOrr.',
    'rrOOrOOyOrrOOOr.',
    'rOOyOOyyOOrOyOrr',
    'rOyyyOyyyOOyyyOr',
    'rOyyyyywyyyyyyOr',
    '.rOyywwwwyyyyOr.',
    '..rOyywwwyyyOr..',
    '...rrOOOOOOOrr..',
    '....rrrrrrrrr...',
  ],
  FxFrame.fire2: [
    ..._blanks(1),
    '...r............',
    '...rr.......r...',
    '..rOr..r....rr..',
    '..rOr.rr...rOr..',
    '.rOOrrOr...rOrr.',
    '.rOyrrOOr.rOOr..',
    '.rOyOrOyOrrOyOr.',
    'rOyyOOOyyOOOyyOr',
    'rOyyyOyyyyOyyyOr',
    'rOyyyyyyywyyyyOr',
    'rOyywyyywwwyyyOr',
    '.rOywwwwwwwyyOr.',
    '..rOyyywwyyyOr..',
    '...rrOOOOOOOrr..',
    '....rrrrrrrrr...',
  ],
  FxFrame.fire3: [
    ..._blanks(2),
    '..........r.....',
    '..r......rr.....',
    '..rr.....rOr....',
    '.rOr..r..rOr..r.',
    '.rOrr.rr.rOOr.rr',
    '.rOOr.rOrrOyr.rr',
    'rrOyOrrOOOOyOrOr',
    'rOOyyOOyyOyyOOOr',
    'rOyyyyOyyyyyyOyr',
    'rOyyyyyywyyyyyOr',
    '.rOyywwwwwyyyOr.',
    '..rOyywwwyyyOr..',
    '...rrOOOOOOOrr..',
    '....rrrrrrrrr...',
  ],
  FxFrame.coffee1: [
    ..._blanks(4),
    '.......e........',
    '........e.......',
    '........e.e.....',
    '.......e.e......',
    '.......e........',
    '........e.......',
    '................',
    '................',
    '......kkkk......',
    '......kwrkk.....',
    '......kwrkk.....',
    '......kkkk......',
  ],
  FxFrame.coffee2: [
    ..._blanks(3),
    '........e.......',
    '.......e........',
    '.......e.e......',
    '........e.e.....',
    '........e.......',
    '.......e........',
    '................',
    '................',
    '................',
    '......kkkk......',
    '......kwrkk.....',
    '......kwrkk.....',
    '......kkkk......',
  ],
};
