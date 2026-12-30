import { useState, type FormEvent } from 'react';
import { ChevronDown, MapPin, Mic, Search } from 'lucide-react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import {
  resolveActiveDeliveryLocation,
  useActiveLocation,
  useLocationActions,
  useLocationFeatureEnabled,
} from '@/features/location';
import { triggerHaptic } from '@/lib/haptics';

/**
 * December 29 Golden Reference hybrid white navigation header.
 * Styled independently in #FFFFFF with #21170F text and #E87524 accent
 * so root dark-theme marketplace tokens never override the header.
 */
export function OrderBhojanGoldenHeader() {
  const navigate = useNavigate();
  const { pathname } = useLocation();
  const locationEnabled = useLocationFeatureEnabled();
  const activeLocation = useActiveLocation();
  const { openSelector } = useLocationActions();
  const deliveryLocation = resolveActiveDeliveryLocation(activeLocation);
  const locationLabel =
    deliveryLocation?.text.shortLabel?.trim() ||
    activeLocation?.displayLabel?.trim() ||
    'Choose delivery location';
  const [searchValue, setSearchValue] = useState('');

  const handleSearch = (event: FormEvent) => {
    event.preventDefault();
    const q = searchValue.trim();
    navigate(q ? `/search?q=${encodeURIComponent(q)}` : '/search');
  };

  const handleVoiceOpen = () => {
    triggerHaptic('light');
    if (typeof window !== 'undefined') {
      window.dispatchEvent(new CustomEvent('ob-voice-agent-open'));
    }
  };

  const isHome = pathname === '/';

  return (
    <header
      data-testid="ob-golden-header"
      data-header-surface="light"
      className="sticky top-0 z-50 w-full border-b border-[#E8E4DE] bg-[#FFFFFF] text-[#21170F] shadow-[0_1px_3px_rgba(33,23,15,0.06)]"
      style={{
        backgroundColor: '#FFFFFF',
        color: '#21170F',
        borderBottomColor: '#E8E4DE',
        paddingTop: 'max(env(safe-area-inset-top, 0px), var(--ob-safe-top, 0px))',
      }}
    >
      {/* Desktop & Tablet Bar */}
      <div className="mx-auto hidden h-16 max-w-7xl items-center justify-between gap-4 px-5 md:flex lg:px-8">
        <div className="flex min-w-0 items-center gap-4">
          <Link to="/" className="flex shrink-0 items-center gap-2.5">
            <img
              src="/brand/orderbhojan-logo.png"
              alt="OrderBhojan"
              className="h-8 w-8 rounded-lg object-cover"
            />
            <span className="text-xl font-extrabold tracking-tight text-[#21170F]">
              Order<span className="text-[#E87524]">Bhojan</span>
            </span>
          </Link>

          <button
            type="button"
            onClick={() => (locationEnabled ? openSelector() : navigate('/search'))}
            className="flex min-w-0 max-w-[230px] items-center gap-2 rounded-xl border border-[#E8E4DE] bg-[#F8F6F3] px-3 py-1.5 text-left transition hover:border-[#E87524]/60 touch-manipulation"
            aria-label={`Delivery location: ${locationLabel}`}
          >
            <MapPin className="h-4 w-4 shrink-0 text-[#E87524]" aria-hidden />
            <div className="min-w-0 flex-1 leading-tight">
              <span className="block text-[9px] font-bold uppercase tracking-wider text-[#777777]">
                Delivering to
              </span>
              <span className="block truncate text-xs font-semibold text-[#21170F]">
                {locationLabel}
              </span>
            </div>
            <ChevronDown className="h-3.5 w-3.5 shrink-0 text-[#777777]" aria-hidden />
          </button>
        </div>

        <form onSubmit={handleSearch} className="min-w-0 flex-1 max-w-2xl">
          <div className="relative flex items-center">
            <Search
              className="pointer-events-none absolute left-4 h-4 w-4 text-[#777777]"
              aria-hidden
            />
            <input
              type="search"
              value={searchValue}
              onChange={(e) => setSearchValue(e.target.value)}
              placeholder="Search for biryani, dosa, curries..."
              aria-label="Search for biryani, dosa, curries"
              className="h-10 w-full rounded-full border border-[#E8E4DE] bg-[#F8F6F3] pl-10 pr-11 text-sm text-[#21170F] placeholder:text-[#777777] focus:border-[#E87524] focus:bg-[#FFFFFF] focus:outline-none"
            />
            <button
              type="button"
              onClick={handleVoiceOpen}
              className="absolute right-1.5 flex h-8 w-8 items-center justify-center rounded-full text-[#E87524] transition hover:bg-[#E87524]/10 touch-manipulation"
              aria-label="Voice ordering assistant"
              data-testid="header-voice-agent-button"
            >
              <Mic className="h-4 w-4" aria-hidden />
            </button>
          </div>
        </form>

        <nav className="flex shrink-0 items-center gap-5" aria-label="Primary">
          <Link
            to="/"
            className={`text-sm font-bold transition ${
              isHome ? 'text-[#E87524]' : 'text-[#21170F] hover:text-[#E87524]'
            }`}
          >
            Home
          </Link>
        </nav>
      </div>

      {/* Mobile Compact White Header */}
      <div className="flex flex-col gap-2 px-3.5 py-2.5 md:hidden">
        <div className="flex items-center justify-between gap-2">
          <Link to="/" className="flex shrink-0 items-center gap-2">
            <img
              src="/brand/orderbhojan-logo.png"
              alt="OrderBhojan"
              className="h-7 w-7 rounded-lg object-cover"
            />
            <span className="text-lg font-extrabold tracking-tight text-[#21170F]">
              Order<span className="text-[#E87524]">Bhojan</span>
            </span>
          </Link>

          <button
            type="button"
            onClick={() => (locationEnabled ? openSelector() : navigate('/search'))}
            className="flex min-w-0 max-w-[56%] items-center gap-1.5 rounded-full border border-[#E8E4DE] bg-[#F8F6F3] px-2.5 py-1 text-left touch-manipulation"
            aria-label={`Delivery location: ${locationLabel}`}
          >
            <MapPin className="h-3.5 w-3.5 shrink-0 text-[#E87524]" aria-hidden />
            <span className="truncate text-xs font-semibold text-[#21170F]">
              {locationLabel}
            </span>
            <ChevronDown className="h-3 w-3 shrink-0 text-[#777777]" aria-hidden />
          </button>
        </div>

        <form onSubmit={handleSearch} className="relative flex items-center">
          <Search
            className="pointer-events-none absolute left-3.5 h-4 w-4 text-[#777777]"
            aria-hidden
          />
          <input
            type="search"
            value={searchValue}
            onChange={(e) => setSearchValue(e.target.value)}
            placeholder="Search for biryani, dosa, curries..."
            aria-label="Search for biryani, dosa, curries"
            className="h-10 w-full rounded-full border border-[#E8E4DE] bg-[#F8F6F3] pl-10 pr-11 text-sm text-[#21170F] placeholder:text-[#777777] focus:border-[#E87524] focus:bg-[#FFFFFF] focus:outline-none"
          />
          <button
            type="button"
            onClick={handleVoiceOpen}
            className="absolute right-1.5 flex h-8 w-8 items-center justify-center rounded-full text-[#E87524] transition hover:bg-[#E87524]/10 touch-manipulation"
            aria-label="Voice ordering assistant"
            data-testid="mobile-header-voice-agent-button"
          >
            <Mic className="h-4 w-4" aria-hidden />
          </button>
        </form>
      </div>
    </header>
  );
}
