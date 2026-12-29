import { AnimatePresence, motion, useReducedMotion } from 'framer-motion';

export type OrderTrackingIllustrationStage =
  | 'placed'
  | 'payment_pending'
  | 'accepted'
  | 'preparing'
  | 'out_for_delivery'
  | 'delivered'
  | 'cancelled';

export interface DeliveryRiderIllustrationProps {
  readonly stage: OrderTrackingIllustrationStage;
  readonly className?: string;
}

export function resolveIllustrationStage(rawStatus: string): OrderTrackingIllustrationStage {
  const upper = String(rawStatus || '').trim().toUpperCase();
  if (['CANCELLED', 'CANCELED', 'REJECTED', 'EXPIRED', 'ACCEPTANCE_EXPIRED', 'FAILED_DELIVERY', 'FAILED'].includes(upper)) {
    return 'cancelled';
  }
  if (upper === 'DELIVERED' || upper === 'COMPLETED') {
    return 'delivered';
  }
  if (
    [
      'OUT_FOR_DELIVERY',
      'DISPATCHED',
      'PICKED_UP',
      'IN_TRANSIT',
      'COURIER_BOOKED',
      'RIDER_ASSIGNED',
      'RIDER_ARRIVING',
      'RIDER_ARRIVED',
      'RIDER_NEAR_CUSTOMER',
      'ON_THE_WAY',
    ].includes(upper)
  ) {
    return 'out_for_delivery';
  }
  if (['PREPARING', 'PREPARATION_DELAYED', 'READY', 'READY_FOR_PICKUP', 'IN_KITCHEN', 'COOKING'].includes(upper)) {
    return 'preparing';
  }
  if (['ACCEPTED', 'CONFIRMED', 'QUEUED_FOR_PREPARATION'].includes(upper)) {
    return 'accepted';
  }
  if (upper === 'PAYMENT_VERIFICATION' || upper === 'PAYMENT_PENDING') {
    return 'payment_pending';
  }
  return 'placed';
}

function ScooterDeliveryRiderSvg({ reduced }: { readonly reduced: boolean }) {
  return (
    <svg
      viewBox="0 0 260 170"
      className="h-full w-full overflow-visible"
      role="img"
      aria-label="Animated delivery partner riding an orange scooter with your food order"
      data-testid="delivery-rider-illustration"
    >
      <defs>
        <radialGradient id="obRiderGlow" cx="50%" cy="55%" r="50%">
          <stop offset="0%" stopColor="#FF7A00" stopOpacity="0.42" />
          <stop offset="60%" stopColor="#EA580C" stopOpacity="0.14" />
          <stop offset="100%" stopColor="#EA580C" stopOpacity="0" />
        </radialGradient>
        <linearGradient id="obScooterBody" x1="0%" y1="0%" x2="100%" y2="100%">
          <stop offset="0%" stopColor="#FF8A1F" />
          <stop offset="55%" stopColor="#EA580C" />
          <stop offset="100%" stopColor="#B43D06" />
        </linearGradient>
        <linearGradient id="obScooterAccent" x1="0%" y1="0%" x2="0%" y2="100%">
          <stop offset="0%" stopColor="#FFD166" />
          <stop offset="100%" stopColor="#F59E0B" />
        </linearGradient>
        <linearGradient id="obDeliveryBox" x1="0%" y1="0%" x2="100%" y2="100%">
          <stop offset="0%" stopColor="#FF7A00" />
          <stop offset="100%" stopColor="#C2410C" />
        </linearGradient>
        <linearGradient id="obHelmet" x1="0%" y1="0%" x2="100%" y2="100%">
          <stop offset="0%" stopColor="#FFF7ED" />
          <stop offset="50%" stopColor="#FDBA74" />
          <stop offset="100%" stopColor="#EA580C" />
        </linearGradient>
        <linearGradient id="obHeadlightBeam" x1="0%" y1="50%" x2="100%" y2="50%">
          <stop offset="0%" stopColor="#FDE68A" stopOpacity="0.55" />
          <stop offset="100%" stopColor="#FDE68A" stopOpacity="0" />
        </linearGradient>
      </defs>

      {/* Ambient orange/gold glow */}
      <motion.ellipse
        cx="132"
        cy="96"
        rx="105"
        ry="62"
        fill="url(#obRiderGlow)"
        animate={reduced ? undefined : { scale: [1, 1.05, 1], opacity: [0.85, 1, 0.85] }}
        transition={reduced ? undefined : { duration: 2.6, repeat: Infinity, ease: 'easeInOut' }}
      />

      {/* Soft ground shadow */}
      <motion.ellipse
        cx="132"
        cy="148"
        rx="74"
        ry="10"
        fill="#000000"
        fillOpacity="0.45"
        animate={reduced ? undefined : { rx: [74, 68, 74], opacity: [0.45, 0.34, 0.45] }}
        transition={reduced ? undefined : { duration: 1.1, repeat: Infinity, ease: 'easeInOut' }}
      />

      {/* Subtle passing road lines */}
      {!reduced ? (
        <motion.g
          animate={{ x: [18, -28] }}
          transition={{ duration: 0.9, repeat: Infinity, ease: 'linear' }}
          opacity="0.45"
        >
          <rect x="42" y="151" width="26" height="3" rx="1.5" fill="#FDBA74" />
          <rect x="115" y="151" width="34" height="3" rx="1.5" fill="#FF7A00" />
          <rect x="188" y="151" width="22" height="3" rx="1.5" fill="#FDBA74" />
        </motion.g>
      ) : null}

      {/* Main Scooter + Rider group */}
      <motion.g
        animate={reduced ? undefined : { y: [0, -3.5, 0], rotate: [0, -0.7, 0.4, 0] }}
        transition={reduced ? undefined : { duration: 1.1, repeat: Infinity, ease: 'easeInOut' }}
        style={{ transformOrigin: '132px 130px' }}
      >
        {/* Headlight beam */}
        <polygon points="195,86 248,74 248,108 195,94" fill="url(#obHeadlightBeam)" />

        {/* Rear wheel */}
        <g transform="translate(82, 128)">
          <motion.g
            animate={reduced ? undefined : { rotate: 360 }}
            transition={reduced ? undefined : { duration: 0.85, repeat: Infinity, ease: 'linear' }}
            style={{ transformOrigin: '0px 0px' }}
          >
            <circle cx="0" cy="0" r="19" fill="#18181B" stroke="#3F3F46" strokeWidth="3" />
            <circle cx="0" cy="0" r="11" fill="#27272A" stroke="#FDBA74" strokeWidth="1.5" />
            <line x1="-10" y1="0" x2="10" y2="0" stroke="#FDBA74" strokeWidth="1.6" />
            <line x1="0" y1="-10" x2="0" y2="10" stroke="#FDBA74" strokeWidth="1.6" />
            <circle cx="0" cy="0" r="3.5" fill="#FF7A00" />
          </motion.g>
        </g>

        {/* Front wheel */}
        <g transform="translate(184, 128)">
          <motion.g
            animate={reduced ? undefined : { rotate: 360 }}
            transition={reduced ? undefined : { duration: 0.85, repeat: Infinity, ease: 'linear' }}
            style={{ transformOrigin: '0px 0px' }}
          >
            <circle cx="0" cy="0" r="19" fill="#18181B" stroke="#3F3F46" strokeWidth="3" />
            <circle cx="0" cy="0" r="11" fill="#27272A" stroke="#FDBA74" strokeWidth="1.5" />
            <line x1="-10" y1="0" x2="10" y2="0" stroke="#FDBA74" strokeWidth="1.6" />
            <line x1="0" y1="-10" x2="0" y2="10" stroke="#FDBA74" strokeWidth="1.6" />
            <circle cx="0" cy="0" r="3.5" fill="#FF7A00" />
          </motion.g>
        </g>

        {/* Exhaust pipe */}
        <rect x="62" y="121" width="24" height="7" rx="3.5" fill="#52525B" />
        <rect x="59" y="122" width="6" height="5" rx="2" fill="#A1A1AA" />

        {/* Scooter chassis & fenders */}
        <path
          d="M66 112 C72 95, 96 95, 114 102 L148 102 L162 72 L176 72 L189 114 C192 122, 174 125, 166 118 L152 122 L95 122 Z"
          fill="url(#obScooterBody)"
        />
        {/* Scooter floorboard & gold trim */}
        <rect x="106" y="114" width="46" height="9" rx="4.5" fill="#27272A" />
        <path d="M74 108 Q102 100 128 108" stroke="url(#obScooterAccent)" strokeWidth="3" fill="none" strokeLinecap="round" />

        {/* Front fork + headlight */}
        <path d="M167 74 L184 127" stroke="#E4E4E7" strokeWidth="4.5" strokeLinecap="round" />
        <path d="M168 62 L179 65 L175 74 L163 72 Z" fill="#27272A" />
        <circle cx="192" cy="89" r="6" fill="#FEF08A" stroke="#F59E0B" strokeWidth="2" />

        {/* Branded insulated food delivery box (with bounce) */}
        <motion.g
          animate={reduced ? undefined : { y: [0, -2.5, 0] }}
          transition={reduced ? undefined : { duration: 0.9, repeat: Infinity, ease: 'easeInOut', delay: 0.1 }}
        >
          <rect x="52" y="62" width="42" height="36" rx="7" fill="url(#obDeliveryBox)" stroke="#FDBA74" strokeWidth="1.8" />
          <rect x="52" y="62" width="42" height="10" rx="5" fill="#FFD166" fillOpacity="0.3" />
          <circle cx="73" cy="81" r="7" fill="#FFF7ED" fillOpacity="0.95" />
          <path d="M70 81 L72.5 83.5 L76.5 78.5" stroke="#EA580C" strokeWidth="2" fill="none" strokeLinecap="round" strokeLinejoin="round" />
        </motion.g>

        {/* Scooter seat */}
        <path d="M92 97 Q112 91 128 98 L124 104 L92 104 Z" fill="#18181B" />

        {/* Rider body + legs */}
        <motion.g
          animate={reduced ? undefined : { y: [0, -1.5, 0], rotate: [0, 0.8, 0] }}
          transition={reduced ? undefined : { duration: 1.1, repeat: Infinity, ease: 'easeInOut' }}
          style={{ transformOrigin: '125px 96px' }}
        >
          {/* Rider leg */}
          <path d="M116 96 L133 102 L127 119" stroke="#1E293B" strokeWidth="9" strokeLinecap="round" strokeLinejoin="round" fill="none" />
          <ellipse cx="129" cy="121" rx="7" ry="4" fill="#F8FAFC" />

          {/* Rider torso (orange & dark courier jacket) */}
          <path d="M107 62 C108 55, 128 55, 132 64 L130 96 L108 96 Z" fill="#EA580C" />
          <path d="M114 62 L125 62 L125 94 L114 94 Z" fill="#FDBA74" fillOpacity="0.3" />

          {/* Rider arm reaching handlebar */}
          <path d="M126 67 L149 77 L166 71" stroke="#F97316" strokeWidth="7" strokeLinecap="round" strokeLinejoin="round" fill="none" />
          <circle cx="167" cy="70" r="4" fill="#C2410C" />

          {/* Rider head & helmet */}
          <motion.g
            animate={reduced ? undefined : { rotate: [0, -2.5, 1.5, 0] }}
            transition={reduced ? undefined : { duration: 2.2, repeat: Infinity, ease: 'easeInOut' }}
            style={{ transformOrigin: '122px 54px' }}
          >
            {/* Friendly face */}
            <circle cx="124" cy="45" r="11" fill="#D97757" />
            <path d="M126 48 Q129 50 132 47" stroke="#7C2D12" strokeWidth="1.4" fill="none" strokeLinecap="round" />
            {/* Helmet shell */}
            <path d="M110 45 C110 31, 136 29, 138 44 L128 45 L112 48 Z" fill="url(#obHelmet)" />
            {/* Tinted visor */}
            <path d="M125 38 L138 39 C139 43, 137 46, 133 46 L125 45 Z" fill="#0F172A" fillOpacity="0.88" />
            <line x1="128" y1="40" x2="135" y2="41" stroke="#FDE68A" strokeWidth="1" strokeOpacity="0.7" strokeLinecap="round" />
          </motion.g>
        </motion.g>
      </motion.g>
    </svg>
  );
}

function PlacedOrPaymentSvg({ isPaymentPending, reduced }: { readonly isPaymentPending: boolean; readonly reduced: boolean }) {
  const accent = isPaymentPending ? '#F59E0B' : '#EA580C';
  return (
    <svg
      viewBox="0 0 180 140"
      className="h-full w-full"
      role="img"
      aria-label={isPaymentPending ? 'Payment verification pending' : 'Order placed'}
      data-testid={isPaymentPending ? 'payment-pending-illustration' : 'order-placed-illustration'}
    >
      <circle cx="90" cy="70" r="56" fill={accent} fillOpacity="0.14" />
      <motion.g
        animate={reduced ? undefined : { y: [0, -3, 0] }}
        transition={reduced ? undefined : { duration: 2.2, repeat: Infinity, ease: 'easeInOut' }}
      >
        <rect x="54" y="28" width="72" height="84" rx="12" fill="#1C1613" stroke={accent} strokeWidth="2.5" />
        <line x1="70" y1="50" x2="110" y2="50" stroke="#FDBA74" strokeWidth="3" strokeLinecap="round" />
        <line x1="70" y1="64" x2="102" y2="64" stroke="#A8A29E" strokeWidth="2.5" strokeLinecap="round" />
        <line x1="70" y1="78" x2="96" y2="78" stroke="#A8A29E" strokeWidth="2.5" strokeLinecap="round" />
        <circle cx="118" cy="96" r="16" fill={accent} />
        <path d="M111 96 L116 101 L125 91" stroke="#FFF7ED" strokeWidth="2.8" fill="none" strokeLinecap="round" strokeLinejoin="round" />
      </motion.g>
    </svg>
  );
}

function RestaurantAcceptedSvg({ reduced }: { readonly reduced: boolean }) {
  return (
    <svg
      viewBox="0 0 180 140"
      className="h-full w-full"
      role="img"
      aria-label="Restaurant accepted your order"
      data-testid="restaurant-accepted-illustration"
    >
      <circle cx="90" cy="70" r="56" fill="#10B981" fillOpacity="0.14" />
      <motion.g
        animate={reduced ? undefined : { scale: [1, 1.04, 1] }}
        transition={reduced ? undefined : { duration: 2.4, repeat: Infinity, ease: 'easeInOut' }}
        style={{ transformOrigin: '90px 70px' }}
      >
        <path d="M46 84 C46 56, 134 56, 134 84 Z" fill="#EA580C" stroke="#FDBA74" strokeWidth="2.2" />
        <rect x="40" y="84" width="100" height="10" rx="5" fill="#F59E0B" />
        <circle cx="90" cy="48" r="6" fill="#FDE68A" />
        <circle cx="128" cy="42" r="15" fill="#10B981" />
        <path d="M121 42 L126 47 L135 37" stroke="#FFFFFF" strokeWidth="2.8" fill="none" strokeLinecap="round" strokeLinejoin="round" />
      </motion.g>
    </svg>
  );
}

function PreparingChefSvg({ reduced }: { readonly reduced: boolean }) {
  return (
    <svg
      viewBox="0 0 180 140"
      className="h-full w-full"
      role="img"
      aria-label="Chef is preparing your meal"
      data-testid="chef-preparing-illustration"
    >
      <circle cx="90" cy="72" r="56" fill="#FF7A00" fillOpacity="0.15" />
      {/* Rising steam wisps */}
      {!reduced ? (
        <motion.g
          animate={{ y: [0, -7, 0], opacity: [0.35, 0.9, 0.35] }}
          transition={{ duration: 1.8, repeat: Infinity, ease: 'easeInOut' }}
        >
          <path d="M72 48 Q68 38 74 30" stroke="#FDE68A" strokeWidth="2.5" fill="none" strokeLinecap="round" />
          <path d="M90 45 Q86 34 92 26" stroke="#FDBA74" strokeWidth="2.5" fill="none" strokeLinecap="round" />
          <path d="M108 48 Q104 38 110 30" stroke="#FDE68A" strokeWidth="2.5" fill="none" strokeLinecap="round" />
        </motion.g>
      ) : null}
      {/* Cooking pot */}
      <rect x="52" y="62" width="76" height="42" rx="14" fill="#EA580C" stroke="#FDBA74" strokeWidth="2" />
      <rect x="42" y="67" width="12" height="7" rx="3.5" fill="#F59E0B" />
      <rect x="126" y="67" width="12" height="7" rx="3.5" fill="#F59E0B" />
      <path d="M62 62 C62 52, 118 52, 118 62 Z" fill="#FFF7ED" fillOpacity="0.9" />
      <ellipse cx="90" cy="112" rx="42" ry="5" fill="#FF7A00" fillOpacity="0.4" />
    </svg>
  );
}

function DeliveredCelebrationSvg({ reduced }: { readonly reduced: boolean }) {
  return (
    <svg
      viewBox="0 0 180 140"
      className="h-full w-full"
      role="img"
      aria-label="Order delivered"
      data-testid="order-delivered-illustration"
    >
      <circle cx="90" cy="70" r="56" fill="#10B981" fillOpacity="0.16" />
      <motion.g
        animate={reduced ? undefined : { scale: [1, 1.05, 1] }}
        transition={reduced ? undefined : { duration: 2.2, repeat: Infinity, ease: 'easeInOut' }}
        style={{ transformOrigin: '90px 70px' }}
      >
        <circle cx="90" cy="70" r="34" fill="#10B981" />
        <path d="M74 70 L85 81 L107 58" stroke="#FFFFFF" strokeWidth="5" fill="none" strokeLinecap="round" strokeLinejoin="round" />
      </motion.g>
      <circle cx="42" cy="44" r="4" fill="#FBBF24" />
      <circle cx="138" cy="40" r="4.5" fill="#FF7A00" />
      <circle cx="142" cy="96" r="3.5" fill="#34D399" />
      <circle cx="40" cy="94" r="3.5" fill="#FDBA74" />
    </svg>
  );
}

function CancelledOrderSvg() {
  return (
    <svg
      viewBox="0 0 180 140"
      className="h-full w-full"
      role="img"
      aria-label="Order cancelled"
      data-testid="order-cancelled-illustration"
    >
      <circle cx="90" cy="70" r="56" fill="#EF4444" fillOpacity="0.14" />
      <circle cx="90" cy="70" r="34" fill="#991B1B" stroke="#F87171" strokeWidth="2.5" />
      <line x1="77" y1="57" x2="103" y2="83" stroke="#FEE2E2" strokeWidth="4.5" strokeLinecap="round" />
      <line x1="103" y1="57" x2="77" y2="83" stroke="#FEE2E2" strokeWidth="4.5" strokeLinecap="round" />
    </svg>
  );
}

export function DeliveryRiderIllustration({ stage, className = '' }: DeliveryRiderIllustrationProps) {
  const prefersReducedMotion = Boolean(useReducedMotion());

  const renderGraphic = () => {
    switch (stage) {
      case 'out_for_delivery':
        return <ScooterDeliveryRiderSvg reduced={prefersReducedMotion} />;
      case 'preparing':
        return <PreparingChefSvg reduced={prefersReducedMotion} />;
      case 'accepted':
        return <RestaurantAcceptedSvg reduced={prefersReducedMotion} />;
      case 'delivered':
        return <DeliveredCelebrationSvg reduced={prefersReducedMotion} />;
      case 'cancelled':
        return <CancelledOrderSvg />;
      case 'payment_pending':
        return <PlacedOrPaymentSvg isPaymentPending reduced={prefersReducedMotion} />;
      case 'placed':
      default:
        return <PlacedOrPaymentSvg isPaymentPending={false} reduced={prefersReducedMotion} />;
    }
  };

  return (
    <div
      className={`mx-auto flex items-center justify-center ${
        stage === 'out_for_delivery' ? 'h-40 w-60 sm:h-44 sm:w-64' : 'h-32 w-44 sm:h-36 sm:w-48'
      } ${className}`}
    >
      <AnimatePresence mode="wait">
        <motion.div
          key={stage}
          initial={prefersReducedMotion ? false : { opacity: 0, scale: 0.94, y: 6 }}
          animate={{ opacity: 1, scale: 1, y: 0 }}
          exit={prefersReducedMotion ? undefined : { opacity: 0, scale: 0.94, y: -6 }}
          transition={prefersReducedMotion ? { duration: 0.01 } : { duration: 0.3, ease: [0.22, 1, 0.36, 1] }}
          className="h-full w-full"
        >
          {renderGraphic()}
        </motion.div>
      </AnimatePresence>
    </div>
  );
}
