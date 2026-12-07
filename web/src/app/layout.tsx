import { ClerkProvider } from '@clerk/nextjs';
import { GoogleAnalytics } from '@next/third-parties/google';
import type { Metadata, Viewport } from 'next';
import type { ReactNode } from 'react';
import { MeProvider } from '@/components/auth/MeProvider';
import { OnboardingGuard } from '@/components/auth/OnboardingGuard';
import { RegisterServiceWorker } from '@/components/RegisterServiceWorker';
import { AppShell } from '@/components/shell/AppShell';
import { PlayerProvider } from '@/components/player/PlayerProvider';
import { LocaleProvider } from '@/lib/locale';
import { isDevSite } from '@/lib/site';
import { inter, notoDevanagari, notoGurmukhi, outfit } from './fonts';
import '../styles/globals.css';
import '../styles/admin.css';

const appUrl = process.env.NEXT_PUBLIC_APP_URL;
const dev = isDevSite(appUrl);

export const metadata: Metadata = {
  metadataBase: new URL('https://listengeet.com'),
  title: { default: 'Geet - Listen to Music Free | listengeet.com', template: '%s | Geet' },
  description:
    'Free music with friends. Listen together, build playlists, and save songs for offline.',
  manifest: '/manifest.webmanifest',
  icons: {
    icon: [
      { url: '/favicon.svg', type: 'image/svg+xml' },
      { url: '/favicon.ico', sizes: 'any' },
      { url: '/icons/favicon-32.png', sizes: '32x32', type: 'image/png' },
    ],
    apple: '/icons/apple-touch-icon.png',
  },
  openGraph: {
    title: 'Geet',
    description: 'Free music with friends.',
    siteName: 'Geet',
    images: [{ url: '/og/geet-default.jpg', width: 1200, height: 630 }],
  },
  twitter: { card: 'summary_large_image', images: ['/og/geet-default.jpg'] },
  robots:
    dev || process.env.VERCEL_ENV !== 'production'
      ? { index: false, follow: false }
      : { index: true, follow: true },
};

export const viewport: Viewport = {
  themeColor: '#000000',
  colorScheme: 'dark',
  width: 'device-width',
  initialScale: 1,
};

export default function RootLayout({ children }: { children: ReactNode }) {
  const fonts = [outfit, inter, notoGurmukhi, notoDevanagari].map((f) => f.variable).join(' ');
  return (
    <html lang="en" className={fonts}>
      <body>
        {dev ? <div className="env-bar" role="presentation" data-testid="dev-bar" /> : null}
        <ClerkProvider
          telemetry={{ disabled: true }}
          signInUrl="/sign-in"
          signUpUrl="/sign-up"
          signInFallbackRedirectUrl="/"
          signUpForceRedirectUrl="/onboarding"
        >
          <MeProvider>
            <LocaleProvider>
              <PlayerProvider>
                <OnboardingGuard />
                <AppShell>{children}</AppShell>
              </PlayerProvider>
            </LocaleProvider>
          </MeProvider>
        </ClerkProvider>
        <RegisterServiceWorker />
        <GoogleAnalytics gaId={process.env.NEXT_PUBLIC_GA_ID || ''} />
      </body>
    </html>
  );
}
