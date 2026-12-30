// The sky, drawn by the GPU: about 9000 stars that turn around the pole, dusk behind them, and hills in front.
// Directions are [azimuth, altitude] in degrees; the picture is a stereographic projection of the half that one looks at.
const hills = `
  float ridge(float a) {
    return 0.035 + 0.022 * sin(a * 3.0 + 1.0) + 0.014 * sin(a * 7.0) + 0.006 * sin(a * 19.0 + 2.0) + 0.0025 * sin(a * 53.0);
  }`;

const starVertex = `
  attribute vec4 star;      // a direction, and how bright
  attribute vec3 tint;
  uniform vec2 look, scale;
  uniform float turn, density;
  varying vec4 color;
  ${hills}
  void main() {
    // Around the pole, which is as high as the latitude: 47 degrees north.
    vec3 pole = vec3(0.0, 0.7314, 0.6820);
    vec3 d = star.xyz * cos(turn) + cross(pole, star.xyz) * sin(turn) + pole * dot(pole, star.xyz) * (1.0 - cos(turn));
    bool isUp = d.y > ridge(atan(d.x, d.z));
    float c = cos(-look.x), s = sin(-look.x);
    d = vec3(d.x * c + d.z * s, d.y, d.z * c - d.x * s);
    c = cos(look.y); s = sin(look.y);
    d = vec3(d.x, d.y * c - d.z * s, d.z * c + d.y * s);
    gl_Position = isUp && d.z > -0.5 ? vec4(d.xy / (1.0 + d.z) * scale, 0.0, 1.0) : vec4(2.0, 2.0, 0.0, 1.0);
    gl_PointSize = (1.2 + 5.5 * star.w * star.w) * density;
    color = vec4(tint, 0.35 + 0.65 * star.w);
  }`;
const starFragment = `
  precision mediump float;
  varying vec4 color;
  void main() {
    float r = length(gl_PointCoord - 0.5) * 2.0;
    float light = smoothstep(1.0, 0.0, r);
    gl_FragColor = vec4(color.rgb, 1.0) * light * light * color.a;
  }`;

const backVertex = `attribute vec2 corner; varying vec2 at; void main() { at = corner; gl_Position = vec4(corner, 0.0, 1.0); }`;
const backFragment = `
  precision highp float;
  varying vec2 at;
  uniform vec2 look, scale;
  ${hills}
  void main() {
    vec2 p = at / scale;
    float r = dot(p, p);
    vec3 d = vec3(2.0 * p, 1.0 - r) / (1.0 + r);
    float c = cos(look.y), s = sin(look.y);
    d = vec3(d.x, d.y * c + d.z * s, d.z * c - d.y * s);
    float height = asin(clamp(d.y, -1.0, 1.0)), a = atan(d.x, d.z) + look.x;
    // The last light is in the west.
    float west = 0.5 - 0.5 * sin(a);
    vec3 zenith = vec3(0.075, 0.130, 0.290), middle = vec3(0.165, 0.275, 0.460), low = mix(vec3(0.300, 0.400, 0.540), vec3(0.930, 0.640, 0.520), west * west);
    vec3 sky = mix(mix(low, middle, smoothstep(0.0, 0.42, height)), zenith, smoothstep(0.25, 1.2, height));
    float edge = ridge(a);
    vec3 land = mix(vec3(0.060, 0.105, 0.165), vec3(0.095, 0.160, 0.225), smoothstep(edge - 0.12, edge, height));
    gl_FragColor = vec4(mix(land, sky, smoothstep(edge - 0.0015, edge + 0.0015, height)), 1.0);
  }`;

function program(gl, vertex, fragment) {
  const made = gl.createProgram();
  for (const [kind, source] of [[gl.VERTEX_SHADER, vertex], [gl.FRAGMENT_SHADER, fragment]]) {
    const shader = gl.createShader(kind);
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader));
    gl.attachShader(made, shader);
  }
  gl.linkProgram(made);
  if (!gl.getProgramParameter(made, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(made));
  return made;
}

// The same stars every time: a small generator with a fixed start.
function stars(count) {
  let state = 20261229;
  const next = () => { state = Math.imul(state ^ (state >>> 15), 0x2c1b3c6d) + 0x6d2b79f5 | 0; return ((state ^ (state >>> 13)) >>> 0) / 4294967296 };
  const data = new Float32Array(count * 7);
  for (let i = 0; i < count; i++) {
    let z = next() * 2 - 1;
    if (i % 2) z = (next() + next() + next() - 1.5) * 0.22;       // half of them are in the band of our galaxy
    const a = next() * 2 * Math.PI, r = Math.sqrt(1 - z * z);
    const [x, y] = [r * Math.cos(a), r * Math.sin(a)];
    const [c, s] = [Math.cos(1.05), Math.sin(1.05)];
    const bright = i % 2 ? next() * 0.35 : next() ** 9;
    const warm = next();
    data.set([x, y * c - z * s, y * s + z * c, bright, 0.85 + 0.15 * warm, 0.90, 1.0 - 0.22 * warm], i * 7);
  }
  return data;
}

export class Sky {
  constructor(canvas, onMove) {
    this.canvas = canvas;
    this.onMove = onMove;
    this.azimuth = 250;
    this.altitude = 36;
    this.zoom = 1.25;
    this.frames = 0;
    const gl = this.gl = canvas.getContext("webgl", { alpha: false, antialias: false });
    if (!gl) return;
    this.back = program(gl, backVertex, backFragment);
    this.front = program(gl, starVertex, starFragment);
    this.count = 9000;
    this.corners = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, this.corners);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
    this.points = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, this.points);
    gl.bufferData(gl.ARRAY_BUFFER, stars(this.count), gl.STATIC_DRAW);
  }

  // One unit of the projection, in pixels of the page.
  get unit() { return Math.max(this.canvas.clientWidth, this.canvas.clientHeight) / 2 * this.zoom }

  turnTo(azimuth, altitude) {
    this.azimuth = (azimuth % 360 + 360) % 360;
    this.altitude = Math.min(88, Math.max(4, altitude));
  }

  // Where a direction is on the canvas; null: behind.
  place(azimuth, altitude) {
    const rad = Math.PI / 180, a = (azimuth - this.azimuth) * rad, h = altitude * rad, t = this.altitude * rad;
    const x = Math.cos(h) * Math.sin(a), y = Math.sin(h), z = Math.cos(h) * Math.cos(a);
    const up = y * Math.cos(t) - z * Math.sin(t), ahead = z * Math.cos(t) + y * Math.sin(t);
    if (ahead < 0) return null;
    return [this.canvas.clientWidth / 2 + x / (1 + ahead) * this.unit, this.canvas.clientHeight / 2 - up / (1 + ahead) * this.unit];
  }

  // The direction of a point on the canvas.
  directionAt(px, py) {
    const x = (px - this.canvas.clientWidth / 2) / this.unit, y = (this.canvas.clientHeight / 2 - py) / this.unit;
    const r = x * x + y * y, t = this.altitude * Math.PI / 180;
    const [dx, up, ahead] = [2 * x / (1 + r), 2 * y / (1 + r), (1 - r) / (1 + r)];
    const dy = up * Math.cos(t) + ahead * Math.sin(t), dz = ahead * Math.cos(t) - up * Math.sin(t);
    const azimuth = Math.round(Math.atan2(dx, dz) * 180 / Math.PI + this.azimuth + 360) % 360;
    return { azimuth, altitude: Math.round(Math.asin(Math.min(1, Math.max(-1, dy))) * 180 / Math.PI) };
  }

  draw(time) {
    const { gl, canvas } = this;
    if (!gl) return;
    const density = window.devicePixelRatio;
    const [width, height] = [Math.round(canvas.clientWidth * density), Math.round(canvas.clientHeight * density)];
    if (canvas.width !== width || canvas.height !== height) { canvas.width = width; canvas.height = height }
    gl.viewport(0, 0, width, height);
    const look = [this.azimuth * Math.PI / 180, this.altitude * Math.PI / 180];
    const scale = [this.unit * 2 / canvas.clientWidth, this.unit * 2 / canvas.clientHeight];
    const use = made => {
      gl.useProgram(made);
      gl.uniform2fv(gl.getUniformLocation(made, "look"), look);
      gl.uniform2fv(gl.getUniformLocation(made, "scale"), scale);
    };
    const feed = (made, name, size, stride, offset) => {
      const at = gl.getAttribLocation(made, name);
      gl.enableVertexAttribArray(at);
      gl.vertexAttribPointer(at, size, gl.FLOAT, false, stride, offset);
    };
    gl.disable(gl.BLEND);
    use(this.back);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.corners);
    feed(this.back, "corner", 2, 0, 0);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.ONE, gl.ONE);
    use(this.front);
    gl.uniform1f(gl.getUniformLocation(this.front, "turn"), time * 0.000004);
    gl.uniform1f(gl.getUniformLocation(this.front, "density"), density);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.points);
    feed(this.front, "star", 4, 28, 0);
    feed(this.front, "tint", 3, 28, 16);
    gl.drawArrays(gl.POINTS, 0, this.count);
    this.frames++;
  }

  // A PNG file. The picture is gone after this turn, so it is drawn again right before.
  picture() {
    this.draw(performance.now());
    return new Promise(done => this.canvas.toBlob(done, "image/png"));
  }

  looking() { return [Math.round(this.azimuth) % 360, Math.round(this.altitude)] }
}
