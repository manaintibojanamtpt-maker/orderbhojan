import { useMemo } from 'react';
import { useLocation, useNavigate, Link } from 'react-router-dom';
import { Home, UtensilsCrossed, ShoppingCart, ShoppingBag, User } from 'lucide-react';
import { useCartStore, cartItemCount } from '@/features/cart/store/cartStore';
import { triggerHaptic } from '@/lib/haptics';

export function OrderBhojanDesktopNav() {
  const navigate = useNavigate();
  const { pathname } = useLocation();

  const totalCartCount = useCartStore((s) => cartItemCount(s.lines));
  const cartPath = '/cart';

  const navItems = useMemo(
    () => [
      { id: 'home', label: 'Home', path: '/', icon: Home, exact: true },
      { id: 'kitchens', label: 'Kitchens', path: '/kitchens', icon: UtensilsCrossed, tag: 'Direct' },
      {
        id: 'cart',
        label: 'Cart',
        path: cartPath,
        icon: ShoppingCart,
        badge: totalCartCount > 0 ? (totalCartCount > 99 ? '99+' : totalCartCount) : undefined,
      },
      { id: 'orders', label: 'Orders', path: '/orders', icon: ShoppingBag },
      { id: 'profile', label: 'Profile', path: '/profile', icon: User },
    ],
    [totalCartCount],
  );

  const isActive = (itemPath: string, exact?: boolean) => {
    if (exact || itemPath === '/') return pathname === '/';
    if (itemPath === '/kitchens') return pathname === '/kitchens' || pathname.startsWith('/kitchens/');
    if (itemPath === '/cart') {
      return pathname === '/cart' || pathname.startsWith('/cart/');
    }
    if (itemPath === '/orders') return pathname === '/orders' || pathname.startsWith('/orders/');
    if (itemPath === '/profile') return pathname === '/profile' || pathname.startsWith('/profile/');
    return pathname.startsWith(itemPath);
  };

  return (
    <nav
      className="hidden md:block sticky top-0 z-40 w-full max-w-full overflow-x-clip border-b border-[var(--ob-border)] bg-[var(--ob-bg)]/95 backdrop-blur-xl transition-colors"
      role="navigation"
      aria-label="Desktop primary navigation"
      data-testid="desktop-primary-nav"
    >
      <div className="mx-auto flex h-16 max-w-7xl items-center justify-between px-4 lg:px-8">
        {/* Brand Logo */}
        <Link
          to="/"
          onClick={() => triggerHaptic('light')}
          className="ob-press flex items-center gap-1.5 lg:gap-2 group shrink-0"
          aria-label="OrderBhojan Home"
        >
          <span className="text-lg lg:text-xl font-extrabold tracking-tight text-[var(--ob-text-primary)]">
            Order<span className="text-[#FA7A1E]">Bhojan</span>
          </span>
          <span className="rounded-full bg-[#FA7A1E]/10 px-1.5 py-0.5 text-[9px] lg:text-[10px] font-bold text-[#FA7A1E]">
            v2
          </span>
        </Link>

        {/* 6 Destination Links */}
        <div className="flex items-center gap-1 lg:gap-2 shrink-0">
          {navItems.map((item) => {
            const active = isActive(item.path, item.exact);
            const Icon = item.icon;
            return (
              <button
                key={item.id}
                type="button"
                onClick={() => {
                  triggerHaptic('light');
                  navigate(item.path);
                }}
                aria-current={active ? 'page' : undefined}
                data-testid={`desktop-nav-${item.id}`}
                className={`ob-press relative flex items-center gap-1.5 lg:gap-2 rounded-xl px-2.5 lg:px-3.5 py-1.5 lg:py-2 text-xs font-bold transition-all ${
                  active
                    ? 'bg-[#FA7A1E]/15 text-[#FA7A1E]'
                    : 'text-[var(--ob-text-secondary)] hover:bg-[var(--ob-surface-strong)] hover:text-[var(--ob-text-primary)]'
                }`}
              >
                <Icon className={`h-4 w-4 shrink-0 ${active ? 'text-[#FA7A1E]' : ''}`} aria-hidden />
                <span>{item.label}</span>

                {item.tag ? (
                  <span
                    className={`hidden lg:inline-block rounded-full px-1.5 py-0.2 text-[9px] font-semibold ${
                      item.tag === 'Direct'
                        ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400'
                        : 'bg-amber-500/15 text-amber-500'
                    }`}
                  >
                    {item.tag}
                  </span>
                ) : null}

                {item.badge !== undefined ? (
                  <span className="flex h-4 min-w-4 lg:h-5 lg:min-w-5 items-center justify-center rounded-full bg-[#FA7A1E] px-1 text-[9px] lg:text-[10px] font-bold text-white shadow-sm">
                    {item.badge}
                  </span>
                ) : null}
              </button>
            );
          })}
        </div>
      </div>
    </nav>
  );
}
