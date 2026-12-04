import { requireNativeModule } from 'expo';

type LensBenchNative = {
  event(name: string): void;
  beginInterval(name: string, animation: boolean): void;
  endInterval(name: string): void;
  thermalState(): number;
  memoryFootprintMB(): number;
  launchString(name: string): string | null;
  launchFlag(name: string): boolean;
  stallMainThread(ms: number): void;
};

const LensBench = requireNativeModule<LensBenchNative>('LensBench');
export default LensBench;
