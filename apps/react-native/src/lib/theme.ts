import { useColorScheme } from 'react-native';

// Tokens from spec/design.md.
export const palette = {
  light: {
    background: '#FFFFFF',
    surface: '#F2F2F7',
    textPrimary: '#000000',
    textSecondary: '#6C6C70',
    separator: '#C6C6C8',
    accent: '#FF2D55',
    detailBackground: '#000000',
  },
  dark: {
    background: '#000000',
    surface: '#1C1C1E',
    textPrimary: '#FFFFFF',
    textSecondary: '#AEAEB2',
    separator: '#38383A',
    accent: '#FF375F',
    detailBackground: '#000000',
  },
} as const;

export type Colors = { [K in keyof (typeof palette)['light']]: string };

export function useColors(): Colors {
  return useColorScheme() === 'dark' ? palette.dark : palette.light;
}

// Type scale (base sizes at the default Dynamic Type setting; RN Text scales with it).
export const type = {
  title: { fontSize: 28, fontWeight: '700' as const },
  headline: { fontSize: 17, fontWeight: '600' as const },
  body: { fontSize: 17, fontWeight: '400' as const },
  subhead: { fontSize: 15, fontWeight: '400' as const },
  caption: { fontSize: 12, fontWeight: '400' as const },
};

export const space = { margin: 16, gap: 16 };
