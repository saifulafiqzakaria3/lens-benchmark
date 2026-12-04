import { launch } from './bench';
import type { Photo } from './store';

export type FeedPage = { page: number; size: number; total: number; has_more: boolean; photos: Photo[] };

export const PAGE_SIZE = 30;

export async function fetchFeed(page: number): Promise<FeedPage> {
  const res = await fetch(`${launch.baseURL}/feed?page=${page}&size=${PAGE_SIZE}`);
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.json();
}

export const feedImageURL = (id: number) => `${launch.baseURL}/images/feed/${id}.jpg`;
export const fullImageURL = (id: number) => `${launch.baseURL}/images/full/${id}.jpg`;
export const ticksURL = () => launch.baseURL.replace(/^http/, 'ws') + '/ticks';

export function cardSize(screenWidth: number, p: Pick<Photo, 'width' | 'height'>) {
  const width = screenWidth - 32;
  const ratio = Math.min(1.25, Math.max(0.5625, p.height / p.width));
  return { width, height: Math.round(width * ratio) };
}

