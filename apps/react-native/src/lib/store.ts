import { create } from 'zustand';

export type Photo = {
  id: number;
  author: string;
  author_url: string;
  alt: string;
  width: number;
  height: number;
  orientation: string;
  avg_color: string;
  palette: string[];
  color_bucket: string;
  likes: number;
};

type LensState = {
  liked: Record<number, boolean>;
  toggleLike: (id: number) => void;
  lastSeen: number;
  markSeen: (index: number) => void;
  // True once feed_ready has fired; shows the bench_feed_ready marker the harness waits for.
  feedReady: boolean;
  setFeedReady: () => void;
  photos: Record<number, Photo>;
  remember: (list: Photo[]) => void;
};

export const useLens = create<LensState>((set) => ({
  liked: {},
  toggleLike: (id) => set((s) => ({ liked: { ...s.liked, [id]: !s.liked[id] } })),
  lastSeen: -1,
  markSeen: (index) => set((s) => (index > s.lastSeen ? { lastSeen: index } : s)),
  feedReady: false,
  setFeedReady: () => set((s) => (s.feedReady ? s : { feedReady: true })),
  photos: {},
  remember: (list) =>
    set((s) => {
      const photos = { ...s.photos };
      for (const p of list) photos[p.id] = p;
      return { photos };
    }),
}));
