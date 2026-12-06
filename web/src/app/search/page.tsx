import { SearchScreen } from './SearchScreen';
import type { Metadata } from 'next';

export const metadata: Metadata = {
  title: 'Search music',
  robots: { index: false, follow: true },
};

export default async function SearchPage({
  searchParams,
}: {
  searchParams: Promise<{ q?: string; language?: string; genre?: string }>;
}) {
  const params = await searchParams;
  return (
    <SearchScreen
      initialQuery={params.q ?? ''}
      initialLanguage={params.language}
      initialGenre={params.genre}
    />
  );
}
