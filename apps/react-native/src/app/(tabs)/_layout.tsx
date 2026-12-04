import { useNavigation } from 'expo-router';
import { NativeTabs } from 'expo-router/native-tabs';
import { useEffect } from 'react';

import { useHero } from '@/features/hero';
import { begin, end, isOpen } from '@/lib/bench';

import { useColors } from '@/lib/theme';

export default function TabsLayout() {
  const colors = useColors();
  // hero (dismiss): the tabs screen re-appearing under the closing detail. Covers the close button,
  // swipe-down and the system back gesture; the interval ends when the stack transition finishes.
  const navigation = useNavigation();
  useEffect(() => {
    const offStart = navigation.addListener('transitionStart' as never, () => {
      // Only when a detail screen is being dismissed (not the tabs' own first appearance).
      if (useHero.getState().detailOpen && !isOpen('hero')) begin('hero', true);
    });
    // When the overlay flight is running, it ends the interval itself.
    const offEnd = navigation.addListener('transitionEnd' as never, () => {
      if (!useHero.getState().flight) end('hero');
    });
    return () => {
      offStart();
      offEnd();
    };
  }, [navigation]);
  return (
    <NativeTabs tintColor={colors.accent}>
      <NativeTabs.Trigger name="index" testID="tab_feed" accessibilityLabel="Feed">
        <NativeTabs.Trigger.Label>Feed</NativeTabs.Trigger.Label>
        <NativeTabs.Trigger.Icon sf="photo.on.rectangle" />
      </NativeTabs.Trigger>
      <NativeTabs.Trigger name="lab" testID="tab_lab" accessibilityLabel="Lab">
        <NativeTabs.Trigger.Label>Lab</NativeTabs.Trigger.Label>
        <NativeTabs.Trigger.Icon sf="flask" />
      </NativeTabs.Trigger>
    </NativeTabs>
  );
}
