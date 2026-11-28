import { useMemo } from 'react';
import { useLocation, useNavigate } from 'react-router-dom';
import { Home, UtensilsCrossed, ShoppingBag, User, ShoppingCart } from 'lucide-react';
import { MarketplaceBottomNavView } from '@bhojan/storefront-design-system/adapters/marketplace/MarketplaceBottomNavView';
import type { MarketplaceNavItem } from '@bhojan/storefront-design-system/adapters/marketplace/types';
import { useDiscoveryFilterStore } from '@/features/discovery/store/discoveryFilterStore';
import { useCategoryStore } from '@/features/experience/store/categoryStore';
import { useCartStore, cartItemCount } from '@/features/cart/store/cartStore';
import { triggerHaptic } from '@/lib/haptics';

function resolveActive(pathname: string, item: MarketplaceNavItem): boolean {
  if (item.id === 'home') return pathname === '/';
  if (item.id === 'kitchens') return pathname === '/kitchens' || pathname.startsWith('/kitchens/');
  if (item.id === 'cart') return pathname === '/cart' || pathname.startsWith('/cart/');
  if (item.id === 'orders') return pathname === '/orders' || pathname.startsWith('/orders/');
  if (item.id === 'profile') return pathname === '/profile' || pathname.startsWith('/profile/');
  return pathname === item.path;
}

export function OrderBhojanBottomNav() {
  const navigate = useNavigate();
  const { pathname } = useLocation();

  const totalCartCount = useCartStore((s) => cartItemCount(s.lines));
  const cartPath = '/cart';

  const navItems = useMemo<MarketplaceNavItem[]>(
    () => [
      { id: 'home', label: 'Home', path: '/', icon: Home },
      { id: 'kitchens', label: 'Kitchens', path: '/kitchens', icon: UtensilsCrossed },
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

  return (
    <MarketplaceBottomNavView
      items={navItems}
      activePath={pathname}
      resolveActive={resolveActive}
      onHaptic={(kind) => triggerHaptic(kind === 'success' ? 'success' : 'light')}
      onNavigate={(path) => {
        navigate(path);
        if (path === '/' || path === '/kitchens') {
          requestAnimationFrame(() => {
            useDiscoveryFilterStore.getState().resetFilters();
            useCategoryStore.getState().clear();
          });
        }
      }}
    />
  );
}
