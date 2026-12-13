// Objects 7c - Boxtown World (Townia Capital + Boxianity Temple + 9 Close Cities)
// Green grass, close cities divided by lakes, blueish shine, 4-chunk trailing cull
// P     : Toggle "Move Yourself Mode" (Arrows = move X/Y, W/S = up/down, Q/E = turn, R/F = tilt)
// 1     : Freefly mode (WASD/Arrows move, SPACE/SHIFT up/down)
// 2     : Keyframe track mode
// C/V/B : Print camera keyframe to console
// T     : Toggle wireframe/solid view

int seed = 77707;
int w = 260;
int h = 260;
float slope = 26.0;
int camMode = 2; // 1 = freefly, 2 = follow camCoor track
boolean moveYourselfMode = false; // Toggled with P
boolean wireframe = false;
boolean cPress = false;

int chunkSize = 4; // 4x4 tiles per chunk
float chunkCullDist = 4.0; // Chunks 4 chunks behind the camera's forward path are culled

float[][] elev = new float[h][w];
boolean[][] lake = new boolean[h][w];
int[][] zoneType = new int[h][w]; // 0 = wilderness, 1 = Townia (capital), 2..10 = 9 cities
Tower[][][] towers = new Tower[h][w][2];

float[] cam = {130, 182, 44, 130, 130, 18, 0, 0, -1, PI / 3.0};
float[] prevCam = new float[6];
float moveSpeed = 0.75;
float turnSpeed = 0.025;
float totSec = 0;

int currentKeyFrame = 0;
int innerFrame = 0;

// {camX, camY, camZ, lookX, lookY, lookZ, framesToNext}
float[][] camCoor = {
  {130.0, 184.0, 46.0, 130.0, 130.0, 16.0, 72.0},
  {130.0, 148.0, 24.0, 130.0, 130.0, 15.0, 60.0},
  {92.0,  168.0, 40.0, 125.0, 130.0, 15.0, 72.0},
  {168.0, 92.0,  46.0, 130.0, 130.0, 15.0, 72.0}
};

class Tower {
  boolean active;
  float bx, by, bw, bd, bh;
  color bodyCol;
  color winCol;
}

class District {
  int cx, cy, radius;
  int minH, maxH;
  color groundCol;

  District(int cx, int cy, int radius, int minH, int maxH, color groundCol) {
    this.cx = cx;
    this.cy = cy;
    this.radius = radius;
    this.minH = minH;
    this.maxH = maxH;
    this.groundCol = groundCol;
  }
}

District townia;
District[] cities = new District[9];
float lakeLevel = 0.34;

void settings() {
  size(1280, 720, P3D);
}

void setup() {
  noiseSeed(seed);
  randomSeed(seed);
  noiseDetail(5, 0.5);

  int midX = w / 2;
  int midY = h / 2;

  // Center capital: Townia (blue & white cubby towers)
  townia = new District(
    midX, midY, 16,
    4, 10,
    color(205, 228, 250)
  );

  // 9 cities placed close to Townia and each other, divided by lakes
  color[] cityGrounds = {
    color(190, 220, 248), color(215, 234, 252), color(175, 210, 244),
    color(200, 225, 248), color(220, 238, 255), color(180, 214, 246),
    color(205, 228, 250), color(195, 222, 248), color(210, 232, 252)
  };

  float ringRadius = 34.0;
  for (int i = 0; i < 9; i++) {
    float ang = -HALF_PI + (TWO_PI * i) / 9.0;
    int cx = int(midX + cos(ang) * ringRadius);
    int cy = int(midY + sin(ang) * ringRadius);
    int rad = int(random(9, 12));
    int minH = int(random(3, 6));
    int maxH = int(random(7, 12));
    cities[i] = new District(cx, cy, rad, minH, maxH, cityGrounds[i]);
  }

  generateWorld();
}

void generateWorld() {
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      float n = noise(x * 0.03, y * 0.03);
      float detail = noise(x * 0.09, y * 0.09) * 0.2;
      elev[y][x] = constrain((n + detail) * 0.85, 0.0, 1.0);
      zoneType[y][x] = 0;
      lake[y][x] = false;
    }
  }

  // Flatten Townia at the center (zone 1)
  flattenDistrict(townia, 1);

  // Flatten the 9 surrounding close cities (zones 2..10)
  for (int i = 0; i < cities.length; i++) {
    flattenDistrict(cities[i], i + 2);
  }

  // Carve lakes between Townia and the 9 cities so they stay divided by water
  carveLakesBetweenDistricts();

  // Populate wide, thick cubby white rectangular towers with blue windows
  for (int y = 1; y < h - 1; y++) {
    for (int x = 1; x < w - 1; x++) {
      for (int z = 0; z < 2; z++) {
        towers[y][x][z] = new Tower();
        towers[y][x][z].active = false;
      }

      if (lake[y][x]) {
        zoneType[y][x] = 0;
        continue;
      }

      // Open courtyard around the exact center of Townia for the Boxianity Temple
      if (zoneType[y][x] == 1 && dist(x, y, townia.cx, townia.cy) < 4.5) {
        continue;
      }

      if (zoneType[y][x] > 0 && (x % 4 != 0) && (y % 4 != 0)) {
        District d = getDistrictForZone(zoneType[y][x]);
        Tower t = towers[y][x][0];
        t.active = true;
        t.bw = random(0.76, 0.94);
        t.bd = random(0.76, 0.94);
        t.bx = x + (1.0 - t.bw) * 0.5;
        t.by = y + (1.0 - t.bd) * 0.5;
        t.bh = random(d.minH, d.maxH);
        t.bodyCol = color(int(random(240, 256)), int(random(246, 256)), 255);
        t.winCol = color(int(random(20, 65)), int(random(125, 190)), int(random(230, 255)));
      }
    }
  }
}

void flattenDistrict(District d, int zId) {
  float targetElev = max(lakeLevel + 0.08, elev[constrain(d.cy, 0, h - 1)][constrain(d.cx, 0, w - 1)]);
  for (int y = max(0, d.cy - d.radius - 2); y <= min(h - 1, d.cy + d.radius + 2); y++) {
    for (int x = max(0, d.cx - d.radius - 2); x <= min(w - 1, d.cx + d.radius + 2); x++) {
      float distToCenter = dist(x, y, d.cx, d.cy);
      if (distToCenter <= d.radius) {
        elev[y][x] = lerp(elev[y][x], targetElev, 0.9);
        zoneType[y][x] = zId;
      } else if (distToCenter <= d.radius + 2) {
        float t = 1.0 - (distToCenter - d.radius) / 2.0;
        elev[y][x] = lerp(elev[y][x], targetElev, t * 0.45);
      }
    }
  }
}

void carveLakesBetweenDistricts() {
  District[] all = new District[10];
  all[0] = townia;
  for (int i = 0; i < 9; i++) all[i + 1] = cities[i];

  for (int y = 1; y < h - 1; y++) {
    for (int x = 1; x < w - 1; x++) {
      if (zoneType[y][x] > 0) continue;

      float d1 = 999999;
      float d2 = 999999;
      for (int i = 0; i < all.length; i++) {
        float d = dist(x, y, all[i].cx, all[i].cy) - all[i].radius;
        if (d < d1) {
          d2 = d1;
          d1 = d;
        } else if (d < d2) {
          d2 = d;
        }
      }

      // Carve lake basins in gaps between neighboring cities/Townia
      float lakeMask = noise(x * 0.075 + 31.7, y * 0.075 + 19.3);
      if ((d1 < 11.0 && d2 < 14.0 && lakeMask > 0.43) || (d1 < 7.0 && lakeMask > 0.56)) {
        elev[y][x] = lakeLevel - 0.05;
        lake[y][x] = true;
      }
    }
  }
}

boolean isGridStreet(int x, int y) {
  return (x % 4 != 0) && (y % 4 != 0);
}

District getDistrictForZone(int zId) {
  if (zId == 1) return townia;
  int idx = constrain(zId - 2, 0, cities.length - 1);
  return cities[idx];
}

void draw() {
  background(148, 206, 250);
  perspective(cam[9], float(width) / height, 0.05, 950);

  handleInput();
  if (!moveYourselfMode) {
    updateCameraTrack();
  }

  camera(cam[0], cam[1], cam[2], cam[3], cam[4], cam[5], cam[6], cam[7], cam[8]);

  // Bluish shine lighting
  ambientLight(125, 150, 185);
  directionalLight(180, 220, 255, -0.45, -0.55, -0.68);
  lightSpecular(150, 205, 255);
  shininess(24.0);

  if (wireframe) {
    stroke(30);
    noFill();
  } else {
    noStroke();
  }

  // Camera forward vector in XY to cull chunks 4 chunks behind the camera
  float fwdX = cam[3] - cam[0];
  float fwdY = cam[4] - cam[1];
  float fwdLen = max(0.0001, sqrt(fwdX * fwdX + fwdY * fwdY));
  fwdX /= fwdLen;
  fwdY /= fwdLen;

  int maxChunkX = (w - 2) / chunkSize;
  int maxChunkY = (h - 2) / chunkSize;

  for (int cy = 0; cy <= maxChunkY; cy++) {
    for (int cx = 0; cx <= maxChunkX; cx++) {
      float chunkCenterX = cx * chunkSize + chunkSize * 0.5;
      float chunkCenterY = cy * chunkSize + chunkSize * 0.5;

      // Signed distance along the camera's look direction (in chunks)
      float forwardDistChunks = ((chunkCenterX - cam[0]) * fwdX + (chunkCenterY - cam[1]) * fwdY) / chunkSize;
      if (forwardDistChunks < -chunkCullDist) {
        continue; // Gone once more than 4 chunks behind the camera's path
      }

      // Skip overly distant chunks outside view radius
      if (dist(cam[0], cam[1], chunkCenterX, chunkCenterY) > 75.0) {
        continue;
      }

      int xStart = cx * chunkSize;
      int xEnd = min(w - 2, xStart + chunkSize - 1);
      int yStart = cy * chunkSize;
      int yEnd = min(h - 2, yStart + chunkSize - 1);

      for (int y = yStart; y <= yEnd; y++) {
        for (int x = xStart; x <= xEnd; x++) {
          drawTerrainTile(x, y);
          if (lake[y][x]) {
            drawLakeTile(x, y);
          } else if (zoneType[y][x] > 0) {
            drawTileTowers(x, y);
          }
        }
      }
    }
  }

  drawBoxianityTemple();
  drawCityMarkers();
}

void drawTerrainTile(int x, int y) {
  float z00 = elev[y][x] * slope;
  float z10 = elev[y][x + 1] * slope;
  float z11 = elev[y + 1][x + 1] * slope;
  float z01 = elev[y + 1][x] * slope;

  if (!wireframe) {
    if (lake[y][x]) {
      fill(32, 82, 138);
    } else if (zoneType[y][x] > 0) {
      District d = getDistrictForZone(zoneType[y][x]);
      fill(!isGridStreet(x, y) ? color(38, 86, 142) : d.groundCol);
    } else {
      // Green grass with a subtle blueish shine blend
      color grassBase = lerpColor(color(46, 136, 54), color(84, 168, 74), elev[y][x]);
      fill(lerpColor(grassBase, color(110, 185, 245), 0.16));
    }
  }

  beginShape(QUADS);
  vertex(x, y, z00);
  vertex(x + 1, y, z10);
  vertex(x + 1, y + 1, z11);
  vertex(x, y + 1, z01);
  endShape();
}

void drawLakeTile(int x, int y) {
  float wz = lakeLevel * slope;
  if (!wireframe) {
    fill(42, 142, 235, 205);
  }
  beginShape(QUADS);
  vertex(x, y, wz);
  vertex(x + 1, y, wz);
  vertex(x + 1, y + 1, wz);
  vertex(x, y + 1, wz);
  endShape();
}

void drawTileTowers(int x, int y) {
  float baseZ = elev[y][x] * slope;
  for (int z = 0; z < 2; z++) {
    Tower t = towers[y][x][z];
    if (!t.active) continue;

    float cx = t.bx + t.bw * 0.5;
    float cy = t.by + t.bd * 0.5;

    // Thick cubby white rectangular tower body with blueish shine
    pushMatrix();
    translate(cx, cy, baseZ + t.bh * 0.5);
    if (!wireframe) fill(lerpColor(t.bodyCol, color(180, 220, 255), 0.18));
    box(t.bw, t.bd, t.bh);
    popMatrix();

    // Blue window bands along the tower height
    if (!wireframe) {
      fill(t.winCol);
      float bandStep = 1.5;
      for (float wz = baseZ + 1.0; wz < baseZ + t.bh - 0.5; wz += bandStep) {
        pushMatrix();
        translate(cx, cy, wz);
        box(t.bw * 0.78, t.bd + 0.03, 0.45);
        popMatrix();

        pushMatrix();
        translate(cx, cy, wz);
        box(t.bw + 0.03, t.bd * 0.78, 0.45);
        popMatrix();
      }
    }
  }
}

// Boxianity Temple in the exact center of Townia (kept distinct from the blue/white towers)
void drawBoxianityTemple() {
  float tx = townia.cx + 0.5;
  float ty = townia.cy + 0.5;
  float tz = elev[townia.cy][townia.cx] * slope;

  pushMatrix();
  translate(tx, ty, tz + 1.0);
  if (!wireframe) fill(185, 180, 170);
  box(7.0, 7.0, 2.0);
  popMatrix();

  pushMatrix();
  translate(tx, ty, tz + 2.5);
  if (!wireframe) fill(215, 210, 200);
  box(5.2, 5.2, 1.0);
  popMatrix();

  pushMatrix();
  translate(tx, ty, tz + 6.0);
  if (!wireframe) fill(242, 236, 214);
  box(3.8, 3.8, 6.0);
  popMatrix();

  pushMatrix();
  translate(tx, ty, tz + 10.5);
  if (!wireframe) fill(255, 220, 65);
  box(2.2, 2.2, 3.0);
  popMatrix();
}

void drawCityMarkers() {
  for (District c : cities) {
    float cz = elev[c.cy][c.cx] * slope;
    pushMatrix();
    translate(c.cx + 0.5, c.cy + 0.5, cz + 8.0);
    if (!wireframe) fill(70, 165, 255);
    box(1.1, 1.1, 16.0);
    popMatrix();
  }
}

void handleInput() {
  if (!keyPressed) {
    cPress = false;
    return;
  }

  // Move Yourself Mode: Arrow keys move X/Y, W/S move up/down
  if (moveYourselfMode) {
    float dx = cam[3] - cam[0];
    float dy = cam[4] - cam[1];
    float ang = atan2(dy, dx);

    if (key == CODED) {
      if (keyCode == UP) {
        moveCam(cos(ang) * moveSpeed, sin(ang) * moveSpeed, 0);
      }
      if (keyCode == DOWN) {
        moveCam(-cos(ang) * moveSpeed, -sin(ang) * moveSpeed, 0);
      }
      if (keyCode == LEFT) {
        moveCam(cos(ang - HALF_PI) * moveSpeed, sin(ang - HALF_PI) * moveSpeed, 0);
      }
      if (keyCode == RIGHT) {
        moveCam(cos(ang + HALF_PI) * moveSpeed, sin(ang + HALF_PI) * moveSpeed, 0);
      }
    } else {
      if (key == 'w' || key == 'W') {
        moveCam(0, 0, moveSpeed);
      }
      if (key == 's' || key == 'S') {
        moveCam(0, 0, -moveSpeed);
      }
      if (key == 'q' || key == 'Q') rotateYaw(-turnSpeed);
      if (key == 'e' || key == 'E') rotateYaw(turnSpeed);
      if (key == 'r' || key == 'R') rotatePitch(turnSpeed);
      if (key == 'f' || key == 'F') rotatePitch(-turnSpeed);
    }
  } else if (camMode == 1) {
    // Standard Freefly Mode
    float dx = cam[3] - cam[0];
    float dy = cam[4] - cam[1];
    float ang = atan2(dy, dx);

    if (keyCode == UP || key == 'w') {
      moveCam(cos(ang) * moveSpeed, sin(ang) * moveSpeed, 0);
    }
    if (keyCode == DOWN || key == 's') {
      moveCam(-cos(ang) * moveSpeed, -sin(ang) * moveSpeed, 0);
    }
    if (keyCode == LEFT || key == 'a') {
      moveCam(cos(ang - HALF_PI) * moveSpeed, sin(ang - HALF_PI) * moveSpeed, 0);
    }
    if (keyCode == RIGHT || key == 'd') {
      moveCam(cos(ang + HALF_PI) * moveSpeed, sin(ang + HALF_PI) * moveSpeed, 0);
    }
    if (key == ' ') {
      moveCam(0, 0, moveSpeed);
    }
    if (keyCode == SHIFT) {
      moveCam(0, 0, -moveSpeed);
    }
    if (key == 'q') rotateYaw(-turnSpeed);
    if (key == 'e') rotateYaw(turnSpeed);
    if (key == 'r') rotatePitch(turnSpeed);
    if (key == 'f') rotatePitch(-turnSpeed);
  }

  if ((key == 'c' || key == 'v' || key == 'b') && !cPress) {
    cPress = true;
    totSec += (key == 'c') ? (1.0 / 24.0) : 1.5;
    println("{" + cam[0] + ", " + cam[1] + ", " + cam[2] + ", " +
            cam[3] + ", " + cam[4] + ", " + cam[5] + ", 60.0}, // " + totSec + "s");
    for (int i = 0; i < 6; i++) prevCam[i] = cam[i];
  }
}

void keyPressed() {
  if (key == 'p' || key == 'P') {
    moveYourselfMode = !moveYourselfMode;
    println("Move Yourself Mode: " + (moveYourselfMode ? "ON (Arrows = move, W/S = up/down)" : "OFF"));
    return;
  }

  if (key == '1') {
    moveYourselfMode = false;
    camMode = 1;
    println("Camera Mode: 1 (Freefly)");
  } else if (key == '2') {
    moveYourselfMode = false;
    camMode = 2;
    currentKeyFrame = 0;
    innerFrame = 0;
    println("Camera Mode: 2 (Keyframe Track)");
  } else if (key == 't' || key == 'T') {
    wireframe = !wireframe;
  }
}

void moveCam(float dx, float dy, float dz) {
  cam[0] += dx; cam[1] += dy; cam[2] += dz;
  cam[3] += dx; cam[4] += dy; cam[5] += dz;
}

void rotateYaw(float delta) {
  float dx = cam[3] - cam[0];
  float dy = cam[4] - cam[1];
  float len = max(0.001, dist(0, 0, dx, dy));
  float ang = atan2(dy, dx) + delta;
  cam[3] = cam[0] + cos(ang) * len;
  cam[4] = cam[1] + sin(ang) * len;
}

void rotatePitch(float delta) {
  float dx = cam[3] - cam[0];
  float dy = cam[4] - cam[1];
  float dz = cam[5] - cam[2];
  float horiz = max(0.001, sqrt(dx * dx + dy * dy));
  float pitch = constrain(atan2(dz, horiz) + delta, -HALF_PI + 0.05, HALF_PI - 0.05);
  float len = max(0.001, dist(0, 0, 0, dx, dy, dz));
  float ang = atan2(dy, dx);
  cam[3] = cam[0] + cos(pitch) * cos(ang) * len;
  cam[4] = cam[1] + cos(pitch) * sin(ang) * len;
  cam[5] = cam[2] + sin(pitch) * len;
}

void updateCameraTrack() {
  if (camMode != 2 || camCoor.length < 2) return;
  if (currentKeyFrame >= camCoor.length - 1) {
    currentKeyFrame = 0;
    innerFrame = 0;
  }

  float steps = max(1.0, camCoor[currentKeyFrame][6]);
  float t = constrain(innerFrame / steps, 0.0, 1.0);
  float[] a = camCoor[currentKeyFrame];
  float[] b = camCoor[currentKeyFrame + 1];

  for (int i = 0; i < 6; i++) {
    cam[i] = lerp(a[i], b[i], t);
  }

  innerFrame++;
  if (innerFrame >= steps) {
    innerFrame = 0;
    currentKeyFrame++;
  }
}
