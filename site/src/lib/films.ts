// The app on film, for the landing: src/assets/landing/<name>.mp4 with its first frame, <name>.webp. A new take only takes
// the place of the two files.
import type { ImageMetadata } from 'astro';

const clips = import.meta.glob<string>('../assets/landing/*.mp4', { eager: true, query: '?url', import: 'default' });
const posters = import.meta.glob<ImageMetadata>('../assets/landing/*.webp', { eager: true, import: 'default' });

export interface Film {
  clip: string;
  poster: ImageMetadata;
}

export function filmOf(name: string): Film {
  const clip = clips[`../assets/landing/${name}.mp4`];
  const poster = posters[`../assets/landing/${name}.webp`];
  if (!clip || !poster) throw new Error(`[films] src/assets/landing has no ${name}.mp4 with its first frame ${name}.webp`);
  return { clip, poster };
}
