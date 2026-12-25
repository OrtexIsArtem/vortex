// Draws thousands of white dots a frame. The graphics card takes them all in one call; where a page can't use it, they are
// drawn one by one. A dot is four numbers: x, y, half its side and its light; one with a side below zero is round.

export interface DotCanvas {
  /** How many of the stars it is good for, from 0 to 1. */
  readonly share: number;
  /** Takes the canvas's size in its own pixels, and how many of them one unit of the picture is. `x` is counted from its middle. */
  resize(width: number, height: number, scale: number): void;
  draw(dots: Float32Array, count: number): void;
}

const vertexShader = `
attribute vec4 dot;
uniform vec3 view;
varying float halfSide;
varying float side;
varying float light;
varying float isRound;
void main() {
  halfSide = abs(dot.z) * view.z;
  // Room for its soft edges: a dot that moves slower than a pixel a frame must not jump from one to the next.
  side = ceil(halfSide * 2.0) + 2.0;
  light = dot.w;
  isRound = dot.z < 0.0 ? 1.0 : 0.0;
  gl_PointSize = side;
  gl_Position = vec4(dot.x * view.z / view.x * 2.0, 1.0 - dot.y * view.z / view.y * 2.0, 0.0, 1.0);
}`;

const fragmentShader = `
precision mediump float;
varying float halfSide;
varying float side;
varying float light;
varying float isRound;
void main() {
  vec2 from = abs(gl_PointCoord - 0.5) * side;
  // How much of this pixel the dot covers.
  vec2 cover = clamp(min(from + 0.5, halfSide) - max(from - 0.5, -halfSide), 0.0, 1.0);
  float square = cover.x * cover.y;
  float disc = clamp(halfSide + 0.5 - length(from), 0.0, 1.0);
  gl_FragColor = vec4(light * mix(square, disc, isRound));
}`;

function onCard(canvas: HTMLCanvasElement, most: number): DotCanvas | null {
  const gl = canvas.getContext('webgl', { antialias: false, depth: false, powerPreference: 'low-power', failIfMajorPerformanceCaveat: true });
  if (!gl) return null;
  let view: WebGLUniformLocation | null = null;
  let size: [number, number, number] = [1, 1, 1];

  const prepare = (): void => {
    const program = gl.createProgram();
    for (const [type, source] of [[gl.VERTEX_SHADER, vertexShader], [gl.FRAGMENT_SHADER, fragmentShader]] as const) {
      const shader = gl.createShader(type)!;
      gl.shaderSource(shader, source);
      gl.compileShader(shader);
      gl.attachShader(program, shader);
    }
    gl.bindAttribLocation(program, 0, 'dot');
    gl.linkProgram(program);
    gl.useProgram(program);
    view = gl.getUniformLocation(program, 'view');
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, most * 16, gl.DYNAMIC_DRAW);
    gl.enableVertexAttribArray(0);
    gl.vertexAttribPointer(0, 4, gl.FLOAT, false, 0, 0);
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
    gl.uniform3f(view, ...size);
  };
  prepare();
  // The card may be taken away, as when a Mac switches between two, and comes back empty.
  canvas.addEventListener('webglcontextlost', (event) => event.preventDefault());
  canvas.addEventListener('webglcontextrestored', prepare);

  return {
    share: 1,
    resize(width, height, scale) {
      size = [width, height, scale];
      gl.viewport(0, 0, width, height);
      gl.uniform3f(view, ...size);
    },
    draw(dots, count) {
      gl.clear(gl.COLOR_BUFFER_BIT);
      gl.bufferSubData(gl.ARRAY_BUFFER, 0, dots.subarray(0, count * 4));
      gl.drawArrays(gl.POINTS, 0, count);
    },
  };
}

function oneByOne(canvas: HTMLCanvasElement): DotCanvas | null {
  const context = canvas.getContext('2d');
  if (!context) return null;
  return {
    share: 0.6,
    resize(width, _, scale) {
      context.setTransform(scale, 0, 0, scale, width / 2, 0);
      context.fillStyle = '#fff';
    },
    draw(dots, count) {
      context.save();
      context.resetTransform();
      context.clearRect(0, 0, canvas.width, canvas.height);
      context.restore();
      for (let i = 0; i < count * 4; i += 4) {
        const half = Math.abs(dots[i + 2]!);
        context.globalAlpha = dots[i + 3]!;
        context.fillRect(dots[i]! - half, dots[i + 1]! - half, 2 * half, 2 * half);
      }
    },
  };
}

/** Room for `most` dots on `canvas`; null where nothing can be drawn at all. */
export const dotCanvas = (canvas: HTMLCanvasElement, most: number): DotCanvas | null => onCard(canvas, most) ?? oneByOne(canvas);
