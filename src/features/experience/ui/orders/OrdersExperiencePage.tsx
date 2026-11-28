import { OrderBhojanOrdersExperience } from '@/presentation/orders/OrderBhojanOrdersExperience';

export type OrdersProviderTab = 'kitchens';

export function OrdersExperiencePage() {
  return (
    <div className="min-h-screen bg-[var(--ob-bg)] pb-32 text-[var(--ob-text-primary)]" data-testid="unified-orders-page">
      <div className="mx-auto max-w-3xl px-4 pt-4 sm:px-6">
        <OrderBhojanOrdersExperience />
      </div>
    </div>
  );
}
