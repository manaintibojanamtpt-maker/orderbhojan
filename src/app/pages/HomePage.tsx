import { HomeExperiencePage } from '@/features/experience';

export interface HomePageProps {
  defaultProvider?: 'all' | 'kitchens';
}

export function HomePage({ defaultProvider }: HomePageProps = {}) {
  return <HomeExperiencePage defaultProvider={defaultProvider} />;
}
