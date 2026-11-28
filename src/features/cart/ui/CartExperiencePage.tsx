import { useNavigate } from 'react-router-dom';
import { ShoppingBag, ArrowLeft } from 'lucide-react';
import { useCartStore, cartItemCount } from '@/features/cart/store/cartStore';
import { OrderBhojanCartExperience } from '@/presentation/cart/OrderBhojanCartExperience';

export type CartProviderTab = 'kitchens';

export function CartExperiencePage() {
  const navigate = useNavigate();
  const directLines = useCartStore((s) => s.lines);
  const directCount = cartItemCount(directLines);

  if (directCount === 0) {
    return (
      <div className="min-h-screen bg-[var(--ob-bg)] text-[var(--ob-text-primary)] pb-32">
        <div className="sticky top-0 z-30 border-b border-[var(--ob-border)] bg-[var(--ob-bg)]/95 backdrop-blur-md px-4 py-3 sm:px-6">
          <div className="mx-auto max-w-2xl flex items-center gap-3">
            <button
              type="button"
              onClick={() => navigate('/')}
              className="ob-press flex h-9 w-9 items-center justify-center rounded-full text-[var(--ob-text-primary)] hover:bg-[var(--ob-surface-strong)]"
              aria-label="Back to home"
            >
              <ArrowLeft className="h-5 w-5" />
            </button>
            <h1 className="text-base font-bold">Your Cart</h1>
          </div>
        </div>

        <div className="mx-auto max-w-md px-4 py-20 text-center space-y-4">
          <div className="mx-auto flex h-20 w-20 items-center justify-center rounded-3xl bg-amber-500/10 text-[#E8720C]">
            <ShoppingBag className="h-10 w-10" />
          </div>
          <h2 className="text-xl font-bold">Your cart is empty</h2>
          <p className="text-xs text-[var(--ob-text-secondary)] leading-relaxed">
            Discover authentic home kitchens with ₹0 platform fees.
          </p>
          <div className="flex flex-col sm:flex-row items-center justify-center gap-2.5 pt-2">
            <button
              type="button"
              onClick={() => navigate('/kitchens')}
              data-testid="browse-direct-kitchens-btn"
              className="ob-press w-full sm:w-auto rounded-xl bg-[#E8720C] px-5 py-2.5 text-xs font-bold text-white shadow-sm hover:bg-[#d06408] transition-colors"
            >
              Browse Home Kitchens
            </button>
          </div>
        </div>
      </div>
    );
  }

  return (
    <div className="min-h-screen bg-[var(--ob-bg)] pb-32 text-[var(--ob-text-primary)]" data-testid="cart-hub-view">
      <div className="mx-auto max-w-2xl px-4 pt-3 sm:px-6">
        <div data-testid="cart-direct-kitchens-panel">
          <OrderBhojanCartExperience />
        </div>
      </div>
    </div>
  );
}
