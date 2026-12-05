'use client';

import dynamic from 'next/dynamic';

const AdminScreen = dynamic(() => import('./AdminScreen'), {
  loading: () => (
    <div className="public-page" aria-busy="true">
      Loading admin tools…
    </div>
  ),
});

export default function AdminPage() {
  return <AdminScreen />;
}
