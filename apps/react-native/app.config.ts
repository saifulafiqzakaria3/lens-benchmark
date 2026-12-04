import type { ExpoConfig } from 'expo/config';

const prefix = process.env.LENS_BUNDLE_PREFIX || 'dev.lens';

const config: ExpoConfig = {
  name: 'Lens RN',
  slug: 'lens-rn',
  version: '1.0.0',
  orientation: 'portrait',
  icon: './assets/images/icon.png',
  scheme: 'lensrn',
  userInterfaceStyle: 'automatic',
  ios: {
    bundleIdentifier: `${prefix}.rn`,
    supportsTablet: false,
    deploymentTarget: '18.0',
    appleTeamId: process.env.LENS_TEAM_ID || undefined,
    infoPlist: {
      NSAppTransportSecurity: { NSAllowsArbitraryLoads: false, NSAllowsLocalNetworking: true },
      NSLocalNetworkUsageDescription: 'Lens loads photos from the benchmark server on your local network.',
      UIRequiresFullScreen: true,
    },
  },
  plugins: ['expo-router', ['expo-splash-screen', { backgroundColor: '#000000' }]],
  experiments: { typedRoutes: true, reactCompiler: true },
};

export default config;
