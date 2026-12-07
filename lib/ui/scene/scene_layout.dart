/// The office scene's size, its sprite sheets, and where things go in it, all
/// in scene pixels: the art is drawn at this size and scaled up by a whole
/// number.
///
/// Pure Dart, because the sprite generator in tool/ imports it too.
library;

const sceneWidth = 96;
const sceneHeight = 64;

/// The frames of assets/sprites/guy.png, left to right. All face right; the
/// scene mirrors them to face left.
enum GuyFrame {
  stand,
  walkA,
  walkB,
  reach,
  punch,
  type1,
  type2,
  relax1,
  relax2,
}

const guyWidth = 16;
const guyHeight = 24;

/// The frames of assets/sprites/fx.png, left to right.
enum FxFrame { spark, sweat1, sweat2, fire1, fire2, fire3, coffee1, coffee2 }

const fxSize = 16;

/// The frames of assets/sprites/screen.png show the monitor in use.
const screenFrameCount = 3;
const screenWidth = 16;
const screenHeight = 10;

/// A top-left corner in the scene.
typedef ScenePoint = ({int x, int y});

/// The guy's top edge; his feet are on the floor.
const guyY = 28;

/// Just past the left edge, where he comes in and leaves.
const offstageX = -guyWidth;

/// Standing left of the punch clock and facing it, on the way in.
const clockInX = 14;

/// Standing right of the punch clock and facing it, on the way out.
const clockOutX = 42;

/// Sitting on the chair at the desk.
const deskX = 50;

const ScenePoint screenAt = (x: 74, y: 29);
const ScenePoint sparkAt = (x: 28, y: 12);
const ScenePoint sweatAt = (x: 50, y: 25);
const ScenePoint fireAt = (x: 74, y: 11);
const ScenePoint coffeeAt = (x: 64, y: 30);
