'use client';

import dynamic from 'next/dynamic';

const AssistantScreen = dynamic(() => import('./AssistantScreen'), {
  loading: () => (
    <div className="public-page" aria-busy="true">
      Loading Ask Geet…
    </div>
  ),
});

export default function AssistantPage() {
  return <AssistantScreen />;
}
