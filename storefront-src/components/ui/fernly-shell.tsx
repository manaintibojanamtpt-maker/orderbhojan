import {
  useCallback,
  useEffect,
  useId,
  useLayoutEffect,
  useMemo,
  useRef,
  useState,
  type CSSProperties,
  type PointerEvent as ReactPointerEvent,
  type ReactNode,
  type RefObject,
} from "react";
import {
  AnimatePresence,
  MotionConfig,
  animate,
  motion,
  useAnimate,
  useMotionValue,
  useReducedMotion,
  useSpring,
  type Variants,
} from "motion/react";
import {
  ArrowUpRight,
  Bell,
  CalendarDays,
  Check,
  ChevronLeft,
  ChevronRight,
  ChevronUp,
  Ellipsis,
  Flag,
  Lock,
  LogOut,
  Moon,
  Search,
  Sun,
  X,
  type LucideIcon,
} from "lucide-react";

export type FernlyTheme = "light" | "dark";

export interface FernlyNavItem {
  id: string;
  label: string;
  shortLabel?: string;
  icon: LucideIcon;
  badge?: number | string;
  disabled?: boolean;
  mobilePrimary?: boolean;
}

export interface FernlyNavGroup {
  id: string;
  label: string;
  items: FernlyNavItem[];
}

export interface FernlyNotice {
  id: string;
  actor: string;
  actorTint?: string;
  verb: string;
  what: string;
  tail?: string;
  ago: string;
  unread: boolean;
  targetId?: string;
}

export interface FernlySidebarSummary {
  title: string;
  subtitle: string;
  progressPct: number;
  actionLabel: string;
  onAction: () => void;
}

export interface FernlyBarDatum {
  d: string;
  full: string;
  v: number;
  kind: "plan" | "mid" | "light" | "dark";
  tooltip?: string;
}

export interface FernlyGaugeSegment {
  key: string;
  label: string;
  value: number;
  tone: "primary" | "strong" | "pending";
}

export interface FernlyCalendarEvent {
  id: string;
  dateIso: string;
  from: string;
  to?: string;
  title: string;
  kind: "meeting" | "team" | "review" | "deadline" | "social";
  categoryLabel?: string;
  actors?: { name: string; tint?: string }[];
}

export const FERNLY_ACCENTS: { id: string; label: string; hex: string }[] = [
  { id: "#1d7347", label: "Forest", hex: "#1d7347" },
  { id: "#b1491d", label: "Ember", hex: "#b1491d" },
  { id: "#0f766e", label: "Teal", hex: "#0f766e" },
  { id: "#1f4fa8", label: "Ocean", hex: "#1f4fa8" },
];

const ACCENT_STORAGE_KEY = "bhojanos_fernly_accent";

export function useFernlyAccent(defaultHex = "#1d7347"): [string, (hex: string) => void] {
  const [accent, setAccentState] = useState<string>(() => {
    if (typeof window === "undefined") return defaultHex;
    try {
      const saved = window.localStorage.getItem(ACCENT_STORAGE_KEY);
      if (saved && FERNLY_ACCENTS.some((a) => a.hex.toLowerCase() === saved.toLowerCase())) {
        return saved;
      }
    } catch {
      // ignore storage errors
    }
    return defaultHex;
  });

  const setAccent = useCallback((hex: string) => {
    setAccentState(hex);
    if (typeof window !== "undefined") {
      try {
        window.localStorage.setItem(ACCENT_STORAGE_KEY, hex);
      } catch {
        // ignore storage errors
      }
    }
  }, []);

  return [accent, setAccent];
}

export const E_OUT: [number, number, number, number] = [0.22, 1, 0.36, 1];
export const E_P4: [number, number, number, number] = [0.16, 1, 0.3, 1];
export const E_IN: [number, number, number, number] = [0.4, 0, 1, 1];
export const E_INOUT: [number, number, number, number] = [0.65, 0, 0.35, 1];

export const fyViewV: Variants = {
  hidden: {},
  show: { transition: { staggerChildren: 0.06, delayChildren: 0.08 } },
  exit: { opacity: 0, y: 12, transition: { duration: 0.2, ease: E_IN } },
};

export const fyCardV: Variants = {
  hidden: { opacity: 0, y: 24, scale: 0.99 },
  show: { opacity: 1, y: 0, scale: 1, transition: { duration: 0.65, ease: E_OUT } },
};

export const fyFileV: Variants = {
  hidden: { opacity: 0, y: 8 },
  show: { opacity: 1, y: 0, transition: { duration: 0.45, ease: E_OUT } },
};

export const fyRowV: Variants = {
  hidden: { opacity: 0, x: 14 },
  show: (i: number) => ({
    opacity: 1,
    x: 0,
    transition: { duration: 0.45, ease: E_OUT, delay: 0.25 + i * 0.035 },
  }),
};

export const FERNLY_SHELL_STYLE = `
.fy-root{
  --fy-safe-top:env(safe-area-inset-top,0px);--fy-safe-right:env(safe-area-inset-right,0px);
  --fy-safe-bottom:env(safe-area-inset-bottom,0px);--fy-safe-left:env(safe-area-inset-left,0px);
  width:100%;min-width:0;min-height:100vh;min-height:100svh;min-height:100dvh;overflow-x:clip;
  --fy-950:color-mix(in srgb,var(--fy-a) 46%,#000);--fy-800:color-mix(in srgb,var(--fy-a) 76%,#000);
  --fy-700:var(--fy-a);--fy-600:color-mix(in oklab,var(--fy-a) 86%,#fff);
  --fy-400:color-mix(in oklab,var(--fy-a) 60%,#fff);--fy-100:color-mix(in oklab,var(--fy-a) 13%,#fff);
  --background:#e9ebe9;--muted:#f5f6f5;--card:#fdfdfc;--card-foreground:#131a15;--foreground:#131a15;
  --muted-foreground:#646d67;--border:#e3e7e4;--ring:var(--fy-600);
  --fy-faint:#6c756f;--fy-hatch:#8d9a92;--fy-text:var(--fy-800);--fy-mark:var(--fy-700);--fy-strong:var(--fy-950);
  --fy-line:var(--fy-950);--fy-soft:var(--fy-100);--fy-mark-bg:#cdeedb;
  --fy-amber:#b06d0a;--fy-amber-bg:#fdf3e2;--fy-rose:#c23b3b;--fy-rose-bg:#fdeceb;
  --fy-shadow:0 1px 2px rgb(19 26 21/.04),0 8px 24px -12px rgb(19 26 21/.10);
  --fy-pop:0 0 0 1px var(--border),0 24px 60px -20px rgb(19 26 21/.35);
  --fy-deep:color-mix(in srgb,var(--fy-950) 55%,#000);--fy-swirl:color-mix(in srgb,var(--fy-400) 22%,transparent);
  font-family:"Plus Jakarta Sans",ui-sans-serif,system-ui,-apple-system,"Segoe UI",sans-serif;
  font-size:15px;line-height:1.45;color:var(--foreground);background:var(--background);
  font-variant-numeric:tabular-nums;-webkit-font-smoothing:antialiased;color-scheme:light;
}
.fy-root.fy-dark{
  --background:#0a0e0b;--muted:#111712;--card:#172019;--card-foreground:#e7eee9;--foreground:#e7eee9;
  --muted-foreground:#9ba69f;--border:#243029;--fy-faint:#8d9891;--fy-hatch:#5f6d65;
  --fy-text:var(--fy-400);--fy-mark:var(--fy-400);--fy-strong:color-mix(in oklab,var(--fy-400) 38%,#eef4f0);
  --fy-line:color-mix(in oklab,var(--fy-400) 60%,transparent);--fy-soft:color-mix(in oklab,var(--fy-a) 24%,#172019);
  --fy-mark-bg:color-mix(in oklab,var(--fy-a) 45%,transparent);
  --fy-amber:#f0b45a;--fy-amber-bg:rgb(240 180 90/.12);--fy-rose:#f39191;--fy-rose-bg:rgb(243 145 145/.12);
  --fy-shadow:0 1px 2px rgb(0 0 0/.3),0 14px 30px -16px rgb(0 0 0/.7);
  --fy-pop:0 0 0 1px var(--border),0 24px 60px -20px rgb(0 0 0/.8);color-scheme:dark;
}
.fy-root *,.fy-root *::before,.fy-root *::after{box-sizing:border-box}
.fy-focus:focus-visible{outline:none;box-shadow:0 0 0 3px var(--card),0 0 0 5px var(--fy-600)}
.fy-focus-in:focus-visible{outline:none;box-shadow:inset 0 0 0 2px var(--fy-600)}
.fy-scroll{scrollbar-width:thin;scrollbar-color:color-mix(in srgb,var(--fy-hatch) 55%,transparent) transparent}
.fy-noscroll{scrollbar-width:none}.fy-noscroll::-webkit-scrollbar{display:none}
.fy-primary{color:#f2f8f4;background:linear-gradient(180deg,var(--fy-700),var(--fy-950))}
.fy-primary:hover{background:linear-gradient(180deg,var(--fy-600),var(--fy-800))}
.fy-ghost{color:var(--foreground);background:var(--card);box-shadow:inset 0 0 0 1.5px var(--fy-line)}
.fy-ghost:hover{background:var(--fy-soft)}
.fy-chip{box-shadow:inset 0 0 0 1.5px var(--fy-line)}.fy-chip:hover{background:var(--fy-soft)}
.fy-hero{color:#f1f8f3;background:linear-gradient(135deg,var(--fy-800) 0%,var(--fy-950) 100%);box-shadow:0 14px 30px -16px color-mix(in srgb,var(--fy-950) 70%,transparent)}
.fy-hero::after{content:"";position:absolute;inset:0;border-radius:inherit;pointer-events:none;background:radial-gradient(90% 80% at 100% 100%,color-mix(in srgb,var(--fy-400) 28%,transparent),transparent 60%)}
.fy-swirl{position:relative;isolation:isolate;overflow:hidden;color:#eef6f1;background:var(--fy-deep)}
.fy-swirl::before{content:"";position:absolute;inset:-40%;z-index:-1;background:
  repeating-radial-gradient(circle at 78% 70%,transparent 0 14px,var(--fy-swirl) 15px 16px),
  radial-gradient(70% 60% at 85% 85%,var(--fy-700),transparent 70%),
  radial-gradient(60% 50% at 10% 0%,var(--fy-950),transparent 70%)}
.fy-hatch{background:repeating-linear-gradient(-45deg,var(--fy-hatch) 0 2.4px,transparent 2.4px 8px);box-shadow:inset 0 0 0 1.5px color-mix(in srgb,var(--fy-hatch) 35%,transparent)}
.fy-sw-hatch{background:repeating-linear-gradient(-45deg,var(--fy-hatch) 0 2px,transparent 2px 5px);box-shadow:inset 0 0 0 1px color-mix(in srgb,var(--fy-hatch) 40%,transparent)}
.fy-stem::after{content:"";position:absolute;left:50%;top:100%;width:1px;height:10px;transform:translateX(-50%);background:var(--fy-hatch)}
.fy-grid{display:grid;gap:12px;grid-template-columns:repeat(2,minmax(0,1fr));
  grid-template-areas:"s1 s2" "s3 s4" "an an" "re re" "pr pr" "tm tm" "pg pg" "tr tr"}
.fy-side{display:contents}
@media (min-width:768px){.fy-grid{gap:16px;grid-template-areas:"s1 s2" "s3 s4" "an an" "re pr" "tm tm" "pg tr"}}
@media (min-width:1280px){
  .fy-grid{grid-template-columns:repeat(12,minmax(0,1fr));grid-template-areas:
    "s1 s1 s1 s2 s2 s2 s3 s3 s3 s4 s4 s4" "an an an an an an re re re sd sd sd" "tm tm tm tm tm pg pg pg pg sd sd sd"}
  .fy-side{display:flex;flex-direction:column;gap:16px;grid-area:sd;min-width:0}
  .fy-side>.fy-grow{flex:1}
}
.fy-kanban{display:grid;gap:14px;grid-template-columns:repeat(4,84%);align-items:start;overflow-x:auto;padding-bottom:6px;scroll-snap-type:x mandatory}
.fy-kanban>*{scroll-snap-align:start}
@media (min-width:768px){.fy-kanban{gap:16px;grid-template-columns:repeat(4,minmax(204px,1fr))}}
.fy-cal{display:grid;gap:12px;grid-template-columns:minmax(0,1fr);grid-template-areas:"month" "agenda" "next"}
@media (min-width:768px){.fy-cal{gap:16px;grid-template-columns:repeat(2,minmax(0,1fr));grid-template-areas:"month month" "agenda next"}}
@media (min-width:1280px){.fy-cal{grid-template-columns:minmax(0,2fr) minmax(280px,1fr);grid-template-rows:auto 1fr;grid-template-areas:"month agenda" "month next"}}
.fy-k-meeting{--c:var(--fy-600)}.fy-k-team{--c:#3b5bdb}.fy-k-review{--c:#b06d0a}.fy-k-deadline{--c:#c23b3b}.fy-k-social{--c:#7a4bc9}
.fy-dark .fy-k-meeting{--c:var(--fy-400)}.fy-dark .fy-k-team{--c:#9db3ff}.fy-dark .fy-k-review{--c:#f0b45a}.fy-dark .fy-k-deadline{--c:#f39191}.fy-dark .fy-k-social{--c:#c7a9ff}
.fy-evt{color:var(--c);background:color-mix(in srgb,var(--c) 13%,transparent)}
.fy-agenda{box-shadow:inset 4px 0 0 var(--c)}
.fy-root mark{background:var(--fy-mark-bg);color:inherit;border-radius:3px}
.fy-set{display:grid;gap:12px;grid-template-columns:minmax(0,1fr);align-items:start}
@media (min-width:768px){.fy-set{gap:16px;grid-template-columns:220px minmax(0,1fr)}}
@media (min-width:1280px){.fy-set{grid-template-columns:260px minmax(0,1fr);max-width:1080px}}
.fy-edge-top{padding-top:var(--fy-safe-top)}
.fy-edge-right{padding-right:var(--fy-safe-right)}
.fy-edge-bottom{padding-bottom:var(--fy-safe-bottom)}
.fy-edge-left{padding-left:var(--fy-safe-left)}
.fy-app-viewport{width:100%;min-width:0;min-height:100vh;min-height:100svh;min-height:100dvh;display:flex}
@media (min-width:1024px){.fy-app-viewport{height:100vh;height:100svh;height:100dvh;min-height:0;overflow:hidden}}
.fy-metric-grid{display:grid;grid-template-columns:repeat(1,minmax(0,1fr));gap:clamp(0.625rem,1.4vw,1rem)}
@media (min-width:360px){.fy-metric-grid{grid-template-columns:repeat(2,minmax(0,1fr))}}
@media (min-width:1024px){.fy-metric-grid{grid-template-columns:repeat(4,minmax(0,1fr))}}
.fy-heat{display:grid;grid-auto-flow:column;grid-template-rows:repeat(7,minmax(0,1fr));grid-template-columns:repeat(20,minmax(0,1fr));gap:3px}
@media (prefers-reduced-motion:reduce){.fy-root *,.fy-root *::before,.fy-root *::after{transition-duration:.01ms!important;animation:none!important}}
`;

const initials = (name: string) =>
  name
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map((w) => w[0].toUpperCase())
    .join("") || "B";

export function FernlyLogo({ className = "" }: { className?: string }) {
  return (
    <svg viewBox="0 0 32 32" className={className} fill="none" stroke="currentColor" strokeWidth={3.2} strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
      <rect x="3.5" y="3.5" width="25" height="25" rx="8.5" />
      <path d="M16 23.5v-9" />
      <path d="M16 16c0-4.2 2.9-6.9 7-6.9 0 4.2-2.9 6.9-7 6.9Z" />
      <path d="M16 19c0-3.3-2.3-5.4-5.6-5.4 0 3.3 2.3 5.4 5.6 5.4Z" />
    </svg>
  );
}

export function FernlyAvatar({
  name,
  tint = "#f4c9b4",
  size = 44,
  ring,
}: {
  name: string;
  tint?: string;
  size?: number;
  ring?: string;
}) {
  return (
    <span
      aria-hidden="true"
      className="grid flex-none place-items-center rounded-full font-semibold tracking-[0.02em] text-[rgb(19_26_21/0.78)]"
      style={{
        width: size,
        height: size,
        background: tint,
        fontSize: Math.round(size * 0.31),
        boxShadow: ring ? `0 0 0 2px ${ring}` : undefined,
      }}
    >
      {initials(name)}
    </span>
  );
}

export function FernlyMagneticButton({
  children,
  className = "",
  onClick,
  label,
  disabled,
  type = "button",
}: {
  children: ReactNode;
  className?: string;
  onClick?: () => void;
  label?: string;
  disabled?: boolean;
  type?: "button" | "submit" | "reset";
}) {
  const reduce = useReducedMotion();
  const mx = useMotionValue(0);
  const my = useMotionValue(0);
  const x = useSpring(mx, { stiffness: 260, damping: 26, mass: 0.6 });
  const y = useSpring(my, { stiffness: 260, damping: 26, mass: 0.6 });
  return (
    <motion.button
      type={type}
      aria-label={label}
      disabled={disabled}
      onClick={onClick}
      style={{ x, y }}
      onPointerMove={(e) => {
        if (reduce || disabled || e.pointerType !== "mouse") return;
        const r = e.currentTarget.getBoundingClientRect();
        mx.set((e.clientX - r.left - r.width / 2) * 0.25);
        my.set((e.clientY - r.top - r.height / 2) * 0.3);
      }}
      onPointerLeave={() => {
        mx.set(0);
        my.set(0);
      }}
      className={`fy-focus inline-flex h-11 items-center justify-center gap-2 whitespace-nowrap rounded-full px-5 text-[14.5px] font-medium transition-[background-color,box-shadow,color] duration-200 disabled:opacity-50 sm:h-12 sm:px-6 sm:text-[15px] ${className}`}
    >
      {children}
    </motion.button>
  );
}

export function FernlyRiseTitle({ text, id }: { text: string; id?: string }) {
  const words = text.split(" ");
  let n = 0;
  return (
    <h1 id={id} aria-label={text} className="text-[28px] font-semibold leading-[1.1] tracking-[-0.035em] text-[var(--foreground)] sm:text-[34px] xl:text-[38px]">
      {words.map((w, wi) => (
        <span key={wi}>
          {wi > 0 ? " " : null}
          <span aria-hidden="true" className="-mb-[0.08em] inline-block overflow-hidden pb-[0.08em] align-top">
            {[...w].map((c, ci) => {
              const i = n++;
              return (
                <motion.span
                  key={ci}
                  className="inline-block"
                  initial={{ y: "115%" }}
                  animate={{ y: "0%" }}
                  transition={{ duration: 0.75, ease: E_P4, delay: 0.03 + i * 0.016 }}
                >
                  {c}
                </motion.span>
              );
            })}
          </span>
        </span>
      ))}
    </h1>
  );
}

export function FernlyViewHead({
  title,
  sub,
  id,
  children,
}: {
  title: string;
  sub?: string;
  id?: string;
  children?: ReactNode;
}) {
  return (
    <div className="mb-5 flex flex-wrap items-end justify-between gap-x-6 gap-y-4 px-1 sm:mb-6 sm:px-0">
      <div>
        <FernlyRiseTitle text={title} id={id} />
        {sub ? (
          <motion.p variants={fyFileV} className="mt-1.5 text-[14.5px] text-[var(--muted-foreground)]">
            {sub}
          </motion.p>
        ) : null}
      </div>
      {children ? (
        <motion.div variants={fyFileV} className="flex w-full flex-wrap gap-2.5 sm:w-auto sm:gap-3">
          {children}
        </motion.div>
      ) : null}
    </div>
  );
}

export function useFernlyCountUp(to: number, { duration = 1.1, delay = 0.25 }: { duration?: number; delay?: number } = {}) {
  const reduce = useReducedMotion();
  const [v, setV] = useState(reduce ? to : 0);
  const cur = useRef(reduce ? to : 0);
  const first = useRef(true);
  useEffect(() => {
    if (reduce) {
      cur.current = to;
      return;
    }
    const c = animate(cur.current, to, {
      duration,
      delay: first.current ? delay : 0,
      ease: E_OUT,
      onUpdate: (x) => {
        cur.current = x;
        setV(x);
      },
    });
    first.current = false;
    return () => c.stop();
  }, [to, reduce, duration, delay]);
  return reduce ? to : v;
}

export function FernlyCountUp({
  value,
  prefix = "",
  suffix = "",
  decimals = 0,
}: {
  value: number;
  prefix?: string;
  suffix?: string;
  decimals?: number;
}) {
  const v = useFernlyCountUp(value);
  const formatted = decimals > 0 ? v.toFixed(decimals) : Math.round(v).toLocaleString("en-IN");
  return (
    <>
      {prefix}
      {formatted}
      {suffix}
    </>
  );
}

export function FernlyCard({
  children,
  className = "",
  area,
  label,
  lift,
}: {
  children: ReactNode;
  className?: string;
  area?: string;
  label?: string;
  lift?: boolean;
}) {
  return (
    <motion.section
      variants={fyCardV}
      aria-label={label}
      whileHover={lift ? { y: -4, transition: { duration: 0.4, ease: E_OUT } } : undefined}
      style={area ? { gridArea: area } : undefined}
      className={`relative min-w-0 rounded-[20px] bg-[var(--card)] p-[18px] text-[var(--card-foreground)] shadow-[var(--fy-shadow)] sm:p-5 ${className}`}
    >
      {children}
    </motion.section>
  );
}

export function FernlyCardTitle({ children, id, className = "" }: { children: ReactNode; id?: string; className?: string }) {
  return (
    <h2 id={id} className={`text-[18px] font-medium tracking-[-0.02em] text-[var(--foreground)] ${className}`}>
      {children}
    </h2>
  );
}

export function FernlyChip({
  children,
  onClick,
  icon: Icon,
  className = "",
}: {
  children: ReactNode;
  onClick?: () => void;
  icon?: LucideIcon;
  className?: string;
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      className={`fy-chip fy-focus inline-flex h-9 flex-none items-center gap-1.5 whitespace-nowrap rounded-full px-3.5 text-sm font-medium text-[var(--foreground)] transition-colors ${className}`}
    >
      {Icon ? <Icon className="h-[15px] w-[15px]" strokeWidth={2} /> : null}
      {children}
    </button>
  );
}

export function FernlySeg<T extends string>({
  options,
  value,
  onChange,
  label,
  id,
}: {
  options: { id: T; label: string }[];
  value: T;
  onChange: (v: T) => void;
  label: string;
  id: string;
}) {
  return (
    <div role="group" aria-label={label} className="fy-noscroll relative inline-flex max-w-full gap-0.5 overflow-x-auto rounded-full bg-[var(--card)] p-[5px] shadow-[var(--fy-shadow)]">
      {options.map((o) => {
        const on = o.id === value;
        return (
          <button
            key={o.id}
            type="button"
            aria-pressed={on}
            onClick={() => onChange(o.id)}
            className={`fy-focus-in relative h-10 flex-none whitespace-nowrap rounded-full px-[18px] text-sm font-medium transition-colors duration-200 ${
              on ? "text-[#f2f8f4]" : "text-[var(--muted-foreground)] hover:text-[var(--foreground)]"
            }`}
          >
            {on ? <motion.span layoutId={`${id}-pill`} className="fy-primary absolute inset-0 rounded-full" transition={{ type: "spring", bounce: 0, duration: 0.45 }} /> : null}
            <span className="relative">{o.label}</span>
          </button>
        );
      })}
    </div>
  );
}

export function FernlyStatCard({
  title,
  value,
  prefix = "",
  suffix = "",
  decimals = 0,
  note,
  trend,
  hero,
  area,
  onOpen,
}: {
  title: string;
  value: number;
  prefix?: string;
  suffix?: string;
  decimals?: number;
  note?: string;
  trend?: string | number;
  hero?: boolean;
  area?: string;
  onOpen?: () => void;
}) {
  return (
    <FernlyCard area={area} lift className={`flex min-h-[144px] flex-col xl:min-h-[160px] ${hero ? "fy-hero" : ""}`}>
      <div className="flex items-start justify-between gap-2.5">
        <h2 className="text-[14.5px] font-medium tracking-[-0.015em] sm:text-[16px]">{title}</h2>
        {onOpen ? (
          <button
            type="button"
            onClick={onOpen}
            aria-label={`Open details for ${title}`}
            className={`fy-focus grid h-[30px] w-[30px] flex-none place-items-center rounded-full transition-[transform,background-color,color] duration-300 [transition-timing-function:cubic-bezier(.22,1,.36,1)] hover:rotate-45 sm:h-[36px] sm:w-[36px] ${
              hero
                ? "bg-[#f1f8f3] text-[var(--fy-950)] hover:bg-[var(--fy-400)]"
                : "shadow-[inset_0_0_0_1.5px_currentColor] hover:bg-[var(--foreground)] hover:text-[var(--card)]"
            }`}
          >
            <ArrowUpRight className="h-4 w-4 sm:h-[18px] sm:w-[18px]" />
          </button>
        ) : null}
      </div>
      <p className="mb-2 mt-auto pt-3 text-[34px] font-semibold leading-none tracking-[-0.04em] sm:text-[42px]">
        <FernlyCountUp value={value} prefix={prefix} suffix={suffix} decimals={decimals} />
      </p>
      {(note || trend !== undefined) ? (
        <p className={`flex items-center gap-2 text-[11.5px] sm:text-[13px] ${hero ? "text-[#b9e6cb]" : trend === undefined ? "text-[var(--fy-text)]" : "text-[var(--muted-foreground)]"}`}>
          {trend !== undefined ? (
            <span className="inline-flex items-center gap-px rounded-[5px] px-1 text-[10.5px] leading-4 shadow-[inset_0_0_0_1px_currentColor]">
              {trend}
              <ChevronUp className="h-2.5 w-2.5" strokeWidth={2.6} />
            </span>
          ) : null}
          {note}
        </p>
      ) : null}
    </FernlyCard>
  );
}

export function FernlyBarsChart({
  title,
  bars,
  srSummary,
  area,
}: {
  title: string;
  bars: FernlyBarDatum[];
  srSummary?: string;
  area?: string;
}) {
  const cardRef = useRef<HTMLElement | null>(null);
  const barRefs = useRef<(HTMLButtonElement | null)[]>([]);
  const tipRef = useRef<HTMLDivElement | null>(null);
  const [sel, setSel] = useState(Math.max(0, bars.length - 1));
  const [pos, setPos] = useState({ x: 0, y: 0 });
  const [ready, setReady] = useState(false);
  const id = useId();

  useLayoutEffect(() => {
    const place = () => {
      const c = cardRef.current;
      const b = barRefs.current[sel];
      const t = tipRef.current;
      if (!c || !b || !t) return;
      const cr = c.getBoundingClientRect();
      const br = b.getBoundingClientRect();
      const rawX = br.left + br.width / 2 - cr.left - t.offsetWidth / 2;
      const rawY = br.top - cr.top - t.offsetHeight - 12;
      setPos({
        x: Math.max(8, Math.min(rawX, Math.max(8, cr.width - t.offsetWidth - 8))),
        y: Math.max(8, rawY),
      });
    };
    place();
    const c = cardRef.current;
    if (!c) return;
    const ro = new ResizeObserver(place);
    ro.observe(c);
    return () => ro.disconnect();
  }, [sel, ready, bars.length]);

  useEffect(() => {
    const t = window.setTimeout(() => setReady(true), 600);
    return () => window.clearTimeout(t);
  }, []);

  const b = bars[sel] ?? bars[0];
  return (
    <motion.section
      ref={(el: HTMLElement | null) => {
        cardRef.current = el;
      }}
      variants={fyCardV}
      style={area ? { gridArea: area } : undefined}
      aria-labelledby={`${id}-h`}
      className="relative flex min-w-0 flex-col rounded-[20px] bg-[var(--card)] p-[18px] text-[var(--card-foreground)] shadow-[var(--fy-shadow)] sm:p-5"
    >
      <FernlyCardTitle id={`${id}-h`}>{title}</FernlyCardTitle>
      {srSummary ? <p className="sr-only">{srSummary}</p> : null}
      <ol
        className="mt-5 grid min-h-[164px] flex-1 gap-2 sm:gap-3"
        style={{ gridTemplateColumns: `repeat(${Math.max(1, bars.length)}, minmax(0, 1fr))` }}
      >
        {bars.map((bar, i) => (
          <li key={`${bar.full}-${i}`} className="grid min-w-0 grid-rows-[1fr_auto] gap-2.5">
            <button
              ref={(el) => {
                barRefs.current[i] = el;
              }}
              type="button"
              aria-label={`${bar.full}, ${bar.tooltip ?? `${bar.v}%`}`}
              aria-pressed={sel === i}
              onPointerEnter={() => setSel(i)}
              onFocus={() => setSel(i)}
              onClick={() => setSel(i)}
              style={{ height: `${Math.max(14, Math.min(100, bar.v))}%` }}
              className="fy-focus relative min-h-9 w-full self-end overflow-hidden rounded-full [-webkit-tap-highlight-color:transparent]"
            >
              <motion.span
                initial={{ y: "101%" }}
                animate={{ y: "0%" }}
                transition={{ duration: 0.85, ease: E_P4, delay: 0.25 + i * 0.05 }}
                className={`absolute inset-0 rounded-[inherit] transition-[filter] hover:brightness-110 ${
                  bar.kind === "plan"
                    ? "fy-hatch"
                    : bar.kind === "mid"
                      ? "bg-[var(--fy-700)]"
                      : bar.kind === "light"
                        ? "bg-[var(--fy-400)]"
                        : "bg-[var(--fy-strong)]"
                }`}
              />
            </button>
            <span aria-hidden="true" className={`text-center text-xs sm:text-sm ${sel === i ? "font-semibold text-[var(--foreground)]" : "text-[var(--fy-faint)]"}`}>
              {bar.d}
            </span>
          </li>
        ))}
      </ol>
      {b ? (
        <motion.div
          ref={tipRef}
          aria-hidden="true"
          initial={{ opacity: 0, scale: 0.8 }}
          animate={{ x: pos.x, y: pos.y, opacity: ready ? 1 : 0, scale: ready ? 1 : 0.8 }}
          transition={{
            x: { duration: 0.35, ease: E_OUT },
            y: { duration: 0.35, ease: E_OUT },
            opacity: { duration: 0.25 },
            scale: { type: "spring", bounce: 0, duration: 0.35 },
          }}
          className="fy-stem pointer-events-none absolute left-0 top-0 z-[2] whitespace-nowrap rounded-[7px] bg-[var(--card)] px-2 py-[3px] text-[11px] font-semibold text-[var(--foreground)] shadow-[0_0_0_1px_var(--border),0_6px_16px_-8px_rgb(19_26_21/0.35)]"
        >
          {b.tooltip ?? `${b.v}%`}
        </motion.div>
      ) : null}
    </motion.section>
  );
}

export function FernlyGauge({
  segments,
  centerPct,
  centerLabel,
}: {
  segments: FernlyGaugeSegment[];
  centerPct: number;
  centerLabel: string;
}) {
  const raw = useId();
  const pid = `fy-hatch-${raw.replace(/[^a-zA-Z0-9_-]/g, "")}`;
  const total = segments.reduce((sum, s) => sum + Math.max(0, s.value), 0);
  const pct = useFernlyCountUp(Math.round(centerPct), { duration: 1.1, delay: 0.3 });
  const segs = segments.reduce<Array<FernlyGaugeSegment & { len: number; off: number }>>((acc, seg) => {
    const prevEnd = acc.reduce((sum, item) => sum + item.len, 0);
    const len = total > 0 ? (Math.max(0, seg.value) / total) * 100 : 0;
    return [...acc, { ...seg, len, off: -prevEnd }];
  }, []);
  const stroke = {
    primary: "var(--fy-700)",
    strong: "var(--fy-strong)",
    pending: `url(#${pid})`,
  };
  const D = "M32 120a98 98 0 0 1 196 0";
  return (
    <div className="relative mx-auto mt-3 grid w-full max-w-[290px] flex-1 place-items-end">
      <svg viewBox="0 0 260 142" className="h-auto w-full overflow-visible" aria-hidden="true">
        <defs>
          <pattern id={pid} patternUnits="userSpaceOnUse" width="8" height="8">
            <rect width="8" height="8" style={{ fill: "var(--card)" }} />
            <path d="M-2 2l4-4M0 8l8-8M6 10l4-4" style={{ stroke: "var(--fy-hatch)", strokeWidth: 2 }} />
          </pattern>
        </defs>
        <path d={D} pathLength={100} fill="none" strokeWidth={44} strokeLinecap="round" style={{ stroke: "var(--muted)" }} />
        {[...segs].reverse().map((s, i) => (
          <motion.path
            key={s.key}
            d={D}
            pathLength={100}
            fill="none"
            strokeWidth={44}
            strokeLinecap="round"
            style={{ stroke: stroke[s.tone] }}
            initial={{ strokeDasharray: "0 100", strokeDashoffset: 0, opacity: 0 }}
            animate={{ strokeDasharray: `${s.len} 100`, strokeDashoffset: s.off, opacity: s.len < 0.5 ? 0 : 1 }}
            transition={{ duration: 1.1, ease: E_INOUT, delay: 0.3 + (segs.length - 1 - i) * 0.08 }}
          />
        ))}
      </svg>
      <p className="absolute inset-x-0 bottom-0 grid justify-items-center">
        <span className="text-[40px] font-semibold leading-none tracking-[-0.05em] xl:text-[46px]">{Math.round(pct)}%</span>
        <span className="mt-1 text-[13px] text-[var(--muted-foreground)]">{centerLabel}</span>
      </p>
    </div>
  );
}

export interface FernlyKanbanColumn<S extends string = string> {
  id: S;
  label: string;
  dot: string;
}

export interface FernlyKanbanItem<S extends string = string> {
  id: string;
  status: S;
  title: string;
}

export function FernlyKanbanBoard<T extends FernlyKanbanItem<S>, S extends string = string>({
  columns,
  items,
  onMoveStatus,
  renderCardBody,
  canTransition,
  emptyLabel = "Drop a card here",
}: {
  columns: FernlyKanbanColumn<S>[];
  items: T[];
  onMoveStatus: (item: T, toStatus: S) => Promise<boolean> | boolean;
  renderCardBody: (item: T, menuButton: ReactNode) => ReactNode;
  canTransition?: (item: T, toStatus: S) => boolean;
  emptyLabel?: string;
}) {
  const [menuId, setMenuId] = useState<string | null>(null);
  const [over, setOver] = useState<S | null>(null);
  const [live, setLive] = useState("");
  const [drag, setDrag] = useState<{ id: string; w: number } | null>(null);
  const wrapRef = useRef<HTMLDivElement | null>(null);
  const dragRef = useRef<{ id: string; from: S; pointerId: number; sx: number; sy: number; offX: number; offY: number; w: number; active: boolean } | null>(null);
  const gx = useMotionValue(0);
  const gy = useMotionValue(0);
  const itemsRef = useRef(items);
  useEffect(() => {
    itemsRef.current = items;
  }, [items]);

  useEffect(() => {
    const onMove = (e: PointerEvent) => {
      const d = dragRef.current;
      const wrap = wrapRef.current;
      if (!d || !wrap || e.pointerId !== d.pointerId) return;
      if (!d.active) {
        if (Math.hypot(e.clientX - d.sx, e.clientY - d.sy) < 6) return;
        d.active = true;
        setMenuId(null);
        setDrag({ id: d.id, w: d.w });
      }
      const wr = wrap.getBoundingClientRect();
      gx.set(e.clientX - wr.left - d.offX);
      gy.set(e.clientY - wr.top - d.offY);
      const under = document.elementFromPoint(e.clientX, e.clientY) as HTMLElement | null;
      const col = under?.closest<HTMLElement>("[data-fy-col]");
      setOver((col?.dataset.fyCol as S) ?? null);
    };
    const onUp = (e: PointerEvent) => {
      const d = dragRef.current;
      if (!d || e.pointerId !== d.pointerId) return;
      dragRef.current = null;
      const targetCol = over;
      setOver(null);
      setDrag(null);
      if (!d.active || !targetCol || targetCol === d.from) return;
      const item = itemsRef.current.find((x) => x.id === d.id);
      if (!item) return;
      void Promise.resolve(onMoveStatus(item, targetCol)).then((ok) => {
        if (ok) {
          const label = columns.find((c) => c.id === targetCol)?.label ?? targetCol;
          setLive(`Moved ${item.title} to ${label}`);
        }
      });
    };
    window.addEventListener("pointermove", onMove);
    window.addEventListener("pointerup", onUp);
    window.addEventListener("pointercancel", onUp);
    return () => {
      window.removeEventListener("pointermove", onMove);
      window.removeEventListener("pointerup", onUp);
      window.removeEventListener("pointercancel", onUp);
    };
  }, [columns, gx, gy, onMoveStatus, over]);

  const startDrag = (e: ReactPointerEvent<HTMLElement>, item: T) => {
    if (e.pointerType === "touch" || e.button !== 0) return;
    if ((e.target as HTMLElement).closest("button,[role=menu]")) return;
    const wrap = wrapRef.current;
    if (!wrap) return;
    const r = e.currentTarget.getBoundingClientRect();
    const wr = wrap.getBoundingClientRect();
    gx.set(r.left - wr.left);
    gy.set(r.top - wr.top);
    dragRef.current = {
      id: item.id,
      from: item.status,
      pointerId: e.pointerId,
      sx: e.clientX,
      sy: e.clientY,
      offX: e.clientX - r.left,
      offY: e.clientY - r.top,
      w: r.width,
      active: false,
    };
  };

  const ghost = drag ? items.find((i) => i.id === drag.id) : undefined;

  return (
    <div ref={wrapRef} className="relative">
      <div className="fy-kanban fy-scroll" style={{ gridTemplateColumns: `repeat(${columns.length}, minmax(220px, 1fr))` }}>
        {columns.map((col) => {
          const colItems = items.filter((i) => i.status === col.id);
          const isOver = over === col.id;
          return (
            <section
              key={col.id}
              data-fy-col={col.id}
              aria-label={`${col.label}, ${colItems.length} items`}
              className={`flex min-h-[340px] min-w-0 flex-col rounded-[20px] p-3.5 transition-[background-color,box-shadow] duration-200 ${
                isOver
                  ? "bg-[var(--fy-soft)] shadow-[inset_0_0_0_2px_var(--fy-400)]"
                  : "bg-[color-mix(in_srgb,var(--card)_55%,transparent)] shadow-[inset_0_0_0_1px_var(--border)]"
              }`}
            >
              <div className="flex items-center gap-2.5 px-1 pb-3 pt-1">
                <span className="h-2.5 w-2.5 rounded-full" style={{ background: col.dot }} />
                <h3 className="text-[15px] font-semibold text-[var(--foreground)]">{col.label}</h3>
                <span className="ml-auto min-w-7 rounded-full bg-[var(--card)] px-2 py-0.5 text-center text-[12.5px] font-semibold shadow-[inset_0_0_0_1px_var(--border)]">
                  {colItems.length}
                </span>
              </div>
              <div className="grid min-h-[60px] min-w-0 flex-1 grid-cols-[minmax(0,1fr)] content-start gap-3">
                {colItems.map((item) => {
                  const isOpen = menuId === item.id;
                  const menuButton = (
                    <button
                      type="button"
                      aria-label={`Move ${item.title}`}
                      aria-haspopup="menu"
                      aria-expanded={isOpen}
                      onClick={() => setMenuId(isOpen ? null : item.id)}
                      className="fy-focus ml-auto grid h-[30px] w-[30px] place-items-center rounded-lg text-[var(--muted-foreground)] hover:bg-[var(--muted)] hover:text-[var(--foreground)]"
                    >
                      <Ellipsis className="h-[18px] w-[18px]" />
                    </button>
                  );
                  return (
                    <motion.article
                      key={item.id}
                      layout
                      onPointerDown={(e) => startDrag(e, item)}
                      className={`relative select-none rounded-2xl bg-[var(--card)] px-3.5 pb-3 pt-3.5 shadow-[var(--fy-shadow)] ${
                        isOpen ? "z-20" : "z-0"
                      } ${drag?.id === item.id ? "opacity-40" : "cursor-grab active:cursor-grabbing"}`}
                    >
                      {renderCardBody(item, menuButton)}
                      <AnimatePresence>
                        {isOpen ? (
                          <motion.div
                            role="menu"
                            aria-label="Move to"
                            initial={{ opacity: 0, scale: 0.92, y: -6 }}
                            animate={{ opacity: 1, scale: 1, y: 0 }}
                            exit={{ opacity: 0, scale: 0.96, transition: { duration: 0.14 } }}
                            className="absolute right-2 top-11 z-30 min-w-[190px] origin-top-right rounded-[14px] bg-[var(--card)] p-1.5 shadow-[var(--fy-pop)]"
                          >
                            <p className="px-2.5 pb-1 pt-2 text-[11.5px] font-semibold uppercase tracking-[0.06em] text-[var(--fy-faint)]">Move to</p>
                            {columns.map((target) => {
                              const here = target.id === item.status;
                              const allowed = !here && (!canTransition || canTransition(item, target.id));
                              return (
                                <button
                                  key={target.id}
                                  type="button"
                                  role="menuitem"
                                  disabled={!allowed}
                                  onClick={() => {
                                    setMenuId(null);
                                    if (!allowed) return;
                                    void Promise.resolve(onMoveStatus(item, target.id)).then((ok) => {
                                      if (ok) setLive(`Moved ${item.title} to ${target.label}`);
                                    });
                                  }}
                                  className={`flex w-full items-center gap-2.5 rounded-[9px] px-2.5 py-2 text-left text-sm outline-none ${
                                    here
                                      ? "cursor-default text-[var(--fy-faint)]"
                                      : !allowed
                                        ? "cursor-not-allowed opacity-45"
                                        : "hover:bg-[var(--fy-soft)] focus-visible:bg-[var(--fy-soft)]"
                                  }`}
                                >
                                  <span className="h-2.5 w-2.5 flex-none rounded-full" style={{ background: target.dot }} />
                                  {target.label}
                                  {here ? <span className="ml-auto text-xs">Current</span> : null}
                                </button>
                              );
                            })}
                          </motion.div>
                        ) : null}
                      </AnimatePresence>
                    </motion.article>
                  );
                })}
                {colItems.length === 0 ? (
                  <p className="rounded-[14px] px-2.5 py-5 text-center text-[13px] text-[var(--fy-faint)] shadow-[inset_0_0_0_1.5px_var(--border)]">
                    {emptyLabel}
                  </p>
                ) : null}
              </div>
            </section>
          );
        })}
      </div>
      {drag && ghost ? (
        <motion.div
          aria-hidden="true"
          className="pointer-events-none absolute left-0 top-0 z-40 rounded-2xl bg-[var(--card)] px-3.5 pb-3 pt-3.5 shadow-[0_24px_50px_-16px_rgb(19_26_21/0.4)]"
          style={{ x: gx, y: gy, width: drag.w }}
          initial={{ scale: 1 }}
          animate={{ scale: 1.03 }}
        >
          {renderCardBody(ghost, <span className="ml-auto h-[30px] w-[30px]" />)}
        </motion.div>
      ) : null}
      <p className="sr-only" aria-live="polite">
        {live}
      </p>
    </div>
  );
}

const fmtMonth = new Intl.DateTimeFormat("en-US", { month: "long", year: "numeric" });
const fmtDow = new Intl.DateTimeFormat("en-US", { weekday: "long" });
const fmtDowShort = new Intl.DateTimeFormat("en-US", { weekday: "short" });
const fmtDayLong = new Intl.DateTimeFormat("en-US", { month: "long", day: "numeric" });
const fmtFull = new Intl.DateTimeFormat("en-US", { weekday: "long", month: "long", day: "numeric", year: "numeric" });
const fmtMon = new Intl.DateTimeFormat("en-US", { month: "short" });

const toIso = (d: Date) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
const fromIso = (k: string) => new Date(`${k}T12:00:00`);

export function FernlyCalendarPanel({
  events,
  weekStart = 1,
  emptyAgendaText = "Nothing scheduled for this day.",
}: {
  events: FernlyCalendarEvent[];
  weekStart?: 0 | 1;
  emptyAgendaText?: string;
}) {
  const [today] = useState(() => {
    const d = new Date();
    d.setHours(12, 0, 0, 0);
    return d;
  });
  const todayIso = toIso(today);
  const [month, setMonth] = useState(() => new Date(today.getFullYear(), today.getMonth(), 1, 12));
  const [dir, setDir] = useState(1);
  const [sel, setSel] = useState(todayIso);

  const byDay = useMemo(() => {
    const map: Record<string, FernlyCalendarEvent[]> = {};
    for (const ev of events) {
      (map[ev.dateIso] ??= []).push(ev);
    }
    for (const list of Object.values(map)) {
      list.sort((a, b) => a.from.localeCompare(b.from));
    }
    return map;
  }, [events]);

  const lead = (month.getDay() - weekStart + 7) % 7;
  const dim = new Date(month.getFullYear(), month.getMonth() + 1, 0).getDate();
  const total = Math.ceil((lead + dim) / 7) * 7;
  const cells = Array.from({ length: total }, (_, i) => new Date(month.getFullYear(), month.getMonth(), 1 - lead + i, 12));
  const mKey = `${month.getFullYear()}-${month.getMonth()}`;

  const goto = (k: string) => {
    const d = fromIso(k);
    const m = new Date(d.getFullYear(), d.getMonth(), 1, 12);
    if (m.getTime() !== month.getTime()) {
      setDir(m > month ? 1 : -1);
      setMonth(m);
    }
    setSel(k);
  };

  const step = (n: number) => {
    setDir(n);
    const m = new Date(month.getFullYear(), month.getMonth() + n, 1, 12);
    setMonth(m);
    const s = fromIso(sel);
    const day = Math.min(s.getDate(), new Date(m.getFullYear(), m.getMonth() + 1, 0).getDate());
    setSel(toIso(new Date(m.getFullYear(), m.getMonth(), day, 12)));
  };

  const selDate = fromIso(sel);
  const agenda = byDay[sel] ?? [];
  const upcoming = events
    .filter((e) => e.dateIso >= todayIso)
    .sort((a, b) => a.dateIso.localeCompare(b.dateIso) || a.from.localeCompare(b.from))
    .slice(0, 5);
  const dow = Array.from({ length: 7 }, (_, i) => fmtDowShort.format(new Date(2026, 0, 4 + weekStart + i)));

  return (
    <div className="fy-cal">
      <FernlyCard area="month" className="flex flex-col" label="Month">
        <div className="flex items-center justify-between gap-3">
          <h2 aria-live="polite" className="text-[20px] font-semibold tracking-[-0.03em] sm:text-[22px]">
            {fmtMonth.format(month)}
          </h2>
          <div className="flex items-center gap-2">
            <FernlyChip icon={CalendarDays} onClick={() => goto(todayIso)}>
              Today
            </FernlyChip>
            <button type="button" aria-label="Previous month" onClick={() => step(-1)} className="fy-focus grid h-10 w-10 place-items-center rounded-full bg-[var(--muted)] transition-colors hover:bg-[var(--fy-soft)]">
              <ChevronLeft className="h-5 w-5" />
            </button>
            <button type="button" aria-label="Next month" onClick={() => step(1)} className="fy-focus grid h-10 w-10 place-items-center rounded-full bg-[var(--muted)] transition-colors hover:bg-[var(--fy-soft)]">
              <ChevronRight className="h-5 w-5" />
            </button>
          </div>
        </div>
        <div aria-hidden="true" className="mb-2 mt-4 grid grid-cols-7 gap-1 md:gap-1.5">
          {dow.map((d) => (
            <span key={d} className="text-center text-xs font-semibold uppercase tracking-[0.06em] text-[var(--fy-faint)]">
              {d}
            </span>
          ))}
        </div>
        <div className="flex-1 overflow-hidden rounded-[14px]">
          <AnimatePresence mode="wait" initial={false} custom={dir}>
            <motion.div
              key={mKey}
              custom={dir}
              variants={{
                enter: (d: number) => ({ x: `${d * 6}%`, opacity: 0 }),
                center: { x: "0%", opacity: 1, transition: { duration: 0.4, ease: E_OUT } },
                out: (d: number) => ({ x: `${-d * 6}%`, opacity: 0, transition: { duration: 0.18, ease: E_IN } }),
              }}
              initial="enter"
              animate="center"
              exit="out"
              className="grid h-full auto-rows-[52px] grid-cols-7 gap-1 md:auto-rows-[minmax(76px,1fr)] md:gap-1.5"
            >
              {cells.map((d) => {
                const k = toIso(d);
                const evts = byDay[k] ?? [];
                const out = d.getMonth() !== month.getMonth();
                const isToday = k === todayIso;
                const on = k === sel;
                return (
                  <button
                    key={k}
                    type="button"
                    data-date={k}
                    aria-pressed={on}
                    aria-label={`${fmtFull.format(d)}${isToday ? ", today" : ""}, ${evts.length} events`}
                    onClick={() => goto(k)}
                    className={`fy-focus relative flex min-w-0 flex-col items-center gap-[3px] rounded-[12px] p-1 text-left transition-[background-color,box-shadow] duration-200 md:items-start md:gap-1.5 md:rounded-[14px] md:p-2 ${
                      on ? "bg-[var(--card)] shadow-[inset_0_0_0_2px_var(--fy-600)]" : out ? "bg-transparent hover:bg-[var(--fy-soft)]" : "bg-[var(--muted)] hover:bg-[var(--fy-soft)]"
                    }`}
                  >
                    <span className={`grid h-7 w-7 place-items-center rounded-full text-[13px] font-semibold md:h-[28px] md:w-[28px] md:text-sm ${isToday ? "bg-[var(--fy-700)] text-[#f2f8f4]" : out ? "text-[var(--fy-faint)] opacity-60" : ""}`}>
                      {d.getDate()}
                    </span>
                    <span aria-hidden="true" className="hidden w-full min-w-0 flex-col gap-1 md:flex">
                      {evts.slice(0, 2).map((e) => (
                        <span key={e.id} className={`fy-evt block max-w-full truncate rounded-md px-1.5 py-0.5 text-[11px] font-semibold fy-k-${e.kind}`}>
                          {e.title}
                        </span>
                      ))}
                      {evts.length > 2 ? <span className="px-1.5 text-[11px] font-semibold text-[var(--muted-foreground)]">+{evts.length - 2} more</span> : null}
                    </span>
                  </button>
                );
              })}
            </motion.div>
          </AnimatePresence>
        </div>
      </FernlyCard>

      <FernlyCard area="agenda" label="Agenda">
        <p className="text-[13px] font-semibold uppercase tracking-[0.06em] text-[var(--fy-text)]">
          {fmtDow.format(selDate)}
          {sel === todayIso ? " · Today" : ""}
        </p>
        <h2 className="mt-0.5 text-[24px] font-semibold tracking-[-0.035em] sm:text-[28px]">{fmtDayLong.format(selDate)}</h2>
        {agenda.length ? (
          <ol className="mt-4 grid gap-2.5">
            {agenda.map((e) => (
              <li key={e.id} className={`fy-agenda grid grid-cols-[64px_1fr] gap-3 rounded-[14px] bg-[var(--muted)] p-3 fy-k-${e.kind}`}>
                <span className="text-[12.5px] font-semibold leading-[1.4] text-[var(--muted-foreground)]">
                  {e.from}
                  {e.to ? <small className="block font-medium text-[var(--fy-faint)]">{e.to}</small> : null}
                </span>
                <span className="min-w-0">
                  <span className="block text-[14.5px] font-semibold leading-[1.3]">{e.title}</span>
                  {e.categoryLabel ? <span className="mt-0.5 block text-xs font-semibold text-[var(--c)]">{e.categoryLabel}</span> : null}
                </span>
              </li>
            ))}
          </ol>
        ) : (
          <p className="mt-4 text-[13.5px] text-[var(--fy-faint)]">{emptyAgendaText}</p>
        )}
      </FernlyCard>

      <FernlyCard area="next" label="Coming up">
        <FernlyCardTitle>Coming up</FernlyCardTitle>
        <ol className="mt-3 grid gap-1">
          {upcoming.map((e) => {
            const d = fromIso(e.dateIso);
            return (
              <li key={e.id}>
                <button
                  type="button"
                  onClick={() => goto(e.dateIso)}
                  className={`fy-focus flex w-full items-center gap-3 rounded-xl p-2 text-left transition-colors hover:bg-[var(--muted)] ${e.dateIso === sel ? "bg-[var(--muted)]" : ""}`}
                >
                  <span className="grid h-[46px] w-[46px] flex-none place-items-center content-center rounded-xl bg-[var(--fy-soft)] leading-none text-[var(--fy-text)]">
                    <b className="text-[17px]">{d.getDate()}</b>
                    <small className="text-[10.5px] font-semibold uppercase">{fmtMon.format(d)}</small>
                  </span>
                  <span className="min-w-0">
                    <span className="block truncate text-sm font-semibold">{e.title}</span>
                    <span className="block text-xs text-[var(--muted-foreground)]">{e.from}</span>
                  </span>
                </button>
              </li>
            );
          })}
          {upcoming.length === 0 ? <li className="p-2 text-[13.5px] text-[var(--fy-faint)]">No upcoming events scheduled.</li> : null}
        </ol>
      </FernlyCard>
    </div>
  );
}

export function FernlyDialog({
  open,
  title,
  onClose,
  children,
  maxWidthClass = "max-w-[460px]",
}: {
  open: boolean;
  title: string;
  onClose: () => void;
  children: ReactNode;
  maxWidthClass?: string;
}) {
  const id = useId();
  useEffect(() => {
    if (!open) return;
    const prevOverflow = document.body.style.overflow;
    document.body.style.overflow = "hidden";
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    document.addEventListener("keydown", onKey);
    return () => {
      document.body.style.overflow = prevOverflow;
      document.removeEventListener("keydown", onKey);
    };
  }, [open, onClose]);

  return (
    <AnimatePresence>
      {open ? (
        <motion.div
          className="fixed inset-0 z-[60] flex items-end justify-center sm:grid sm:place-items-center"
          style={{
            paddingTop: "max(0.75rem, var(--fy-safe-top))",
            paddingRight: "max(0.75rem, var(--fy-safe-right))",
            paddingBottom: "max(0.75rem, var(--fy-safe-bottom))",
            paddingLeft: "max(0.75rem, var(--fy-safe-left))",
          }}
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
        >
          <button type="button" tabIndex={-1} aria-label="Close dialog" className="absolute inset-0 cursor-default bg-[rgb(13_24_17/0.4)] backdrop-blur-[3px]" onClick={onClose} />
          <motion.div
            role="dialog"
            aria-modal="true"
            aria-labelledby={id}
            initial={{ opacity: 0, y: 14, scale: 0.98 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: 8, scale: 0.98, transition: { duration: 0.16 } }}
            transition={{ duration: 0.3, ease: E_OUT }}
            className={`fy-scroll relative grid w-full ${maxWidthClass} max-h-[calc(100dvh-1.5rem-var(--fy-safe-top)-var(--fy-safe-bottom))] gap-4 overflow-y-auto overscroll-contain rounded-[22px] bg-[var(--card)] p-4 text-[var(--foreground)] shadow-[0_30px_80px_-20px_rgb(19_26_21/0.45)] sm:p-6`}
          >
            <div className="flex items-center justify-between gap-3">
              <h2 id={id} className="text-[20px] font-semibold tracking-[-0.03em] sm:text-[22px]">
                {title}
              </h2>
              <button type="button" onClick={onClose} aria-label="Close" className="fy-focus grid h-9 w-9 place-items-center rounded-full text-[var(--muted-foreground)] hover:bg-[var(--muted)] hover:text-[var(--foreground)]">
                <X className="h-5 w-5" />
              </button>
            </div>
            {children}
          </motion.div>
        </motion.div>
      ) : null}
    </AnimatePresence>
  );
}

export function FernlyAppearanceControls({
  theme,
  onThemeChange,
  accent,
  onAccentChange,
}: {
  theme: FernlyTheme;
  onThemeChange: (t: FernlyTheme) => void;
  accent: string;
  onAccentChange: (hex: string) => void;
}) {
  return (
    <div className="grid gap-6">
      <div>
        <p className="text-[13.5px] font-semibold text-[var(--muted-foreground)]">Theme</p>
        <div role="radiogroup" aria-label="Theme" className="mt-2.5 flex flex-wrap gap-2.5">
          {(["light", "dark"] as const).map((t) => {
            const on = theme === t;
            const Icon = t === "light" ? Sun : Moon;
            return (
              <button
                key={t}
                type="button"
                role="radio"
                aria-checked={on}
                onClick={() => onThemeChange(t)}
                className={`fy-focus inline-flex h-11 items-center gap-2.5 rounded-full pl-2 pr-4 text-[14.5px] font-medium transition-all ${
                  on
                    ? "bg-[var(--fy-soft)] text-[var(--foreground)] shadow-[inset_0_0_0_2px_var(--fy-600)]"
                    : "bg-[var(--muted)] text-[var(--muted-foreground)] shadow-[inset_0_0_0_1.5px_var(--border)] hover:text-[var(--foreground)]"
                }`}
              >
                <span className={`grid h-7 w-7 place-items-center rounded-full ${on ? "fy-primary" : "bg-[var(--card)]"}`}>
                  <Icon className="h-4 w-4" strokeWidth={2} />
                </span>
                {t === "light" ? "Light" : "Dark"}
              </button>
            );
          })}
        </div>
      </div>

      <div>
        <p className="text-[13.5px] font-semibold text-[var(--muted-foreground)]">Accent</p>
        <div role="radiogroup" aria-label="Accent" className="mt-2.5 flex flex-wrap gap-2.5">
          {FERNLY_ACCENTS.map((a) => {
            const on = a.hex.toLowerCase() === accent.toLowerCase();
            return (
              <button
                key={a.id}
                type="button"
                role="radio"
                aria-checked={on}
                onClick={() => onAccentChange(a.hex)}
                className={`fy-focus inline-flex h-11 items-center gap-2.5 rounded-full pl-2 pr-4 text-[14.5px] font-medium transition-all ${
                  on
                    ? "bg-[var(--fy-soft)] text-[var(--foreground)] shadow-[inset_0_0_0_2px_var(--fy-600)]"
                    : "bg-[var(--muted)] text-[var(--muted-foreground)] shadow-[inset_0_0_0_1.5px_var(--border)] hover:text-[var(--foreground)]"
                }`}
              >
                <span className="grid h-7 w-7 place-items-center rounded-full text-white" style={{ background: a.hex }}>
                  {on ? <Check className="h-4 w-4" strokeWidth={2.6} /> : null}
                </span>
                {a.label}
              </button>
            );
          })}
        </div>
      </div>
    </div>
  );
}

function ShellSidebar({
  navGroups,
  activeNavId,
  onNavigate,
  workspaceName,
  workspaceBadge,
  logoSrc,
  sidebarSummary,
  onLogout,
}: {
  navGroups: FernlyNavGroup[];
  activeNavId: string;
  onNavigate: (id: string) => void;
  workspaceName: string;
  workspaceBadge?: string;
  logoSrc?: string;
  sidebarSummary?: FernlySidebarSummary;
  onLogout?: () => void;
}) {
  const reduce = useReducedMotion();
  const [scope, run] = useAnimate<HTMLSpanElement>();
  const refs = useRef<Record<string, HTMLButtonElement | null>>({});
  const lastY = useRef<number | null>(null);

  useLayoutEffect(() => {
    const el = refs.current[activeNavId];
    const rail = scope.current;
    if (!el || !rail) return;
    const y = el.offsetTop + (el.offsetHeight - 40) / 2;
    if (lastY.current === null || reduce) {
      run(rail, { y, opacity: 1 }, { duration: 0 });
      if (lastY.current === null && !reduce) run(rail, { scaleY: [0, 1] }, { duration: 0.55, delay: 0.35, ease: E_OUT });
    } else {
      run(rail, { y }, { duration: 0.45, ease: E_INOUT });
    }
    lastY.current = y;
  }, [activeNavId, reduce, run, scope]);

  return (
    <motion.aside
      aria-label="Primary"
      initial={{ opacity: 0, x: -20 }}
      animate={{ opacity: 1, x: 0 }}
      transition={{ duration: 0.55, ease: E_OUT }}
      className="fy-scroll hidden h-full w-[216px] flex-none flex-col overflow-y-auto overscroll-contain rounded-[26px] bg-[var(--muted)] pb-[18px] pt-[22px] lg:flex xl:w-[252px]"
    >
      <div className="flex items-center gap-3 px-[24px]">
        {logoSrc ? (
          <img src={logoSrc} alt={workspaceName} className="h-9 w-9 flex-none rounded-xl object-contain" />
        ) : (
          <FernlyLogo className="h-10 w-10 flex-none text-[var(--fy-mark)]" />
        )}
        <div className="min-w-0">
          <span className="block truncate text-[20px] font-semibold tracking-[-0.03em] text-[var(--foreground)]">{workspaceName}</span>
          {workspaceBadge ? (
            <span className="block truncate text-[11px] font-semibold uppercase tracking-[0.08em] text-[var(--fy-text)]">{workspaceBadge}</span>
          ) : null}
        </div>
      </div>

      <div className="relative mt-7">
        <span ref={scope} aria-hidden="true" className="pointer-events-none absolute left-0 top-0 z-[1] h-10 w-[5px] origin-center rounded-r-md bg-[var(--fy-700)] opacity-0" />
        {navGroups.map((g, gi) => (
          <nav key={g.id} aria-labelledby={`fy-nav-${g.id}`} className={gi ? "mt-5" : ""}>
            <p id={`fy-nav-${g.id}`} className="px-7 pb-2.5 text-xs font-medium uppercase tracking-[0.06em] text-[var(--fy-faint)]">
              {g.label}
            </p>
            <ul>
              {g.items.map((n) => {
                const on = n.id === activeNavId;
                const Icon = n.icon;
                return (
                  <li key={n.id}>
                    <button
                      ref={(el) => {
                        refs.current[n.id] = el;
                      }}
                      type="button"
                      disabled={n.disabled}
                      aria-current={on ? "page" : undefined}
                      onClick={() => onNavigate(n.id)}
                      className={`fy-focus-in relative flex w-full items-center gap-3.5 px-7 py-2.5 text-left text-[15px] transition-colors duration-200 ${
                        n.disabled
                          ? "cursor-not-allowed opacity-45"
                          : on
                            ? "font-semibold text-[var(--foreground)]"
                            : "text-[var(--muted-foreground)] hover:text-[var(--foreground)]"
                      }`}
                    >
                      <Icon className={`h-[20px] w-[20px] flex-none transition-colors ${on ? "text-[var(--fy-mark)]" : ""}`} strokeWidth={1.7} />
                      <span className="truncate">{n.label}</span>
                      {n.badge !== undefined && Number(n.badge) > 0 ? (
                        <span className="ml-auto rounded-md bg-[var(--fy-950)] px-[7px] py-0.5 text-[10.5px] font-semibold text-[#f0f7f2]">
                          {n.badge}
                        </span>
                      ) : n.disabled ? (
                        <Lock aria-hidden="true" className="ml-auto h-3.5 w-3.5 flex-none text-[var(--fy-faint)]" strokeWidth={2} />
                      ) : null}
                    </button>
                  </li>
                );
              })}
            </ul>
          </nav>
        ))}
      </div>

      {sidebarSummary ? (
        <div className="fy-swirl mx-[18px] mt-6 rounded-[20px] px-4 pb-4 pt-[18px]">
          <span className="grid h-[26px] w-[26px] place-items-center rounded-full bg-[#eef6f1] text-[#071a10]">
            <Flag className="h-[14px] w-[14px]" strokeWidth={2} />
          </span>
          <p className="mt-3 text-[17px] font-semibold leading-[1.2] tracking-[-0.02em]">{sidebarSummary.title}</p>
          <p className="mt-1.5 text-xs text-[#b9d4c3]">{sidebarSummary.subtitle}</p>
          <div className="mt-3 h-1.5 overflow-hidden rounded-full bg-[rgb(238_246_241/0.18)]">
            <motion.div
              className="h-full origin-left rounded-full bg-[#eef6f1]"
              initial={{ scaleX: 0 }}
              animate={{ scaleX: Math.max(0, Math.min(1, sidebarSummary.progressPct / 100)) }}
              transition={{ duration: 0.9, ease: E_OUT, delay: 0.45 }}
            />
          </div>
          <button
            type="button"
            onClick={sidebarSummary.onAction}
            className="mt-4 block w-full rounded-full bg-[var(--fy-800)] p-2.5 text-center text-[13.5px] font-semibold text-inherit transition-colors hover:bg-[var(--fy-700)] focus-visible:outline-none focus-visible:shadow-[0_0_0_2px_#eef6f1]"
          >
            {sidebarSummary.actionLabel}
          </button>
        </div>
      ) : null}

      {onLogout ? (
        <div className="mt-auto px-[18px] pt-4">
          <button
            type="button"
            onClick={onLogout}
            className="fy-focus flex w-full items-center gap-3 rounded-full px-4 py-2.5 text-sm font-medium text-[var(--muted-foreground)] transition-colors hover:bg-[var(--card)] hover:text-[var(--fy-rose)]"
          >
            <LogOut className="h-[18px] w-[18px]" strokeWidth={1.8} />
            Sign out
          </button>
        </div>
      ) : null}
    </motion.aside>
  );
}

function ShellTabBar({
  navGroups,
  activeNavId,
  onNavigate,
  onLogout,
}: {
  navGroups: FernlyNavGroup[];
  activeNavId: string;
  onNavigate: (id: string) => void;
  onLogout?: () => void;
}) {
  const [open, setOpen] = useState(false);
  const moreRef = useRef<HTMLButtonElement | null>(null);
  const sheetRef = useRef<HTMLDivElement | null>(null);
  const sheetId = useId();
  const allItems = useMemo(() => navGroups.flatMap((g) => g.items), [navGroups]);
  const primaryItems = useMemo(() => {
    const flagged = allItems.filter((i) => i.mobilePrimary);
    return (flagged.length >= 3 ? flagged : allItems).slice(0, 3);
  }, [allItems]);
  const primaryIds = useMemo(() => new Set(primaryItems.map((i) => i.id)), [primaryItems]);
  const moreGroups = useMemo(
    () =>
      navGroups
        .map((g) => ({ ...g, items: g.items.filter((i) => !primaryIds.has(i.id)) }))
        .filter((g) => g.items.length > 0),
    [navGroups, primaryIds],
  );
  const moreOn = !primaryIds.has(activeNavId);

  useEffect(() => {
    if (!open) return;
    const key = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        setOpen(false);
        moreRef.current?.focus();
      }
    };
    document.addEventListener("keydown", key);
    return () => document.removeEventListener("keydown", key);
  }, [open]);

  const cell = (on: boolean) =>
    `fy-focus-in relative flex h-14 w-full flex-col items-center justify-center gap-1 rounded-full text-[11px] font-semibold leading-none transition-colors sm:text-[12px] ${
      on ? "text-[#f2f8f4]" : "text-[var(--muted-foreground)] hover:text-[var(--foreground)]"
    }`;
  const pill = <motion.span layoutId="fy-shell-tab-pill" className="fy-primary absolute inset-0 rounded-full" transition={{ type: "spring", bounce: 0, duration: 0.45 }} />;

  return (
    <div className="lg:hidden">
      <AnimatePresence>
        {open ? (
          <motion.button
            key="scrim"
            type="button"
            tabIndex={-1}
            aria-label="Close more pages"
            onClick={() => setOpen(false)}
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
            className="fixed inset-0 z-[39] cursor-default bg-[rgb(13_24_17/0.32)] backdrop-blur-[2px]"
          />
        ) : null}
      </AnimatePresence>
      <AnimatePresence>
        {open ? (
          <motion.div
            key="sheet"
            ref={sheetRef}
            id={sheetId}
            role="dialog"
            aria-modal="true"
            aria-label="More pages"
            initial={{ opacity: 0, y: 16, scale: 0.97 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: 10, scale: 0.98, transition: { duration: 0.16 } }}
            transition={{ type: "spring", bounce: 0, duration: 0.45 }}
            className="fy-scroll fixed inset-x-3 bottom-[calc(84px+var(--fy-safe-bottom))] z-[41] mx-auto max-h-[calc(68dvh-var(--fy-safe-bottom))] max-w-[460px] origin-bottom-right overflow-y-auto rounded-[22px] bg-[var(--card)] p-2.5 shadow-[var(--fy-pop)] sm:inset-x-4"
          >
            <div className="flex items-center justify-between px-2.5 pb-1 pt-1">
              <p className="text-[15px] font-semibold">Navigation</p>
              <button type="button" onClick={() => setOpen(false)} aria-label="Close" className="fy-focus grid h-9 w-9 place-items-center rounded-full text-[var(--muted-foreground)] hover:bg-[var(--muted)] hover:text-[var(--foreground)]">
                <X className="h-[18px] w-[18px]" />
              </button>
            </div>
            {moreGroups.map((g) => (
              <nav key={g.id} aria-labelledby={`fy-more-${g.id}`} className="mt-1">
                <p id={`fy-more-${g.id}`} className="px-3 pb-1.5 pt-2 text-[11px] font-medium uppercase tracking-[0.06em] text-[var(--fy-faint)]">
                  {g.label}
                </p>
                <ul className="grid gap-0.5">
                  {g.items.map((n) => {
                    const on = n.id === activeNavId;
                    const Icon = n.icon;
                    return (
                      <li key={n.id}>
                        <button
                          type="button"
                          disabled={n.disabled}
                          aria-current={on ? "page" : undefined}
                          onClick={() => {
                            onNavigate(n.id);
                            setOpen(false);
                          }}
                          className={`fy-focus-in flex h-11 w-full items-center gap-3 rounded-[14px] px-3 text-left text-[14.5px] transition-colors ${
                            n.disabled
                              ? "cursor-not-allowed opacity-45"
                              : on
                                ? "bg-[var(--fy-soft)] font-semibold text-[var(--foreground)]"
                                : "text-[var(--muted-foreground)] hover:bg-[var(--muted)] hover:text-[var(--foreground)]"
                          }`}
                        >
                          <Icon className={`h-5 w-5 flex-none ${on ? "text-[var(--fy-mark)]" : ""}`} strokeWidth={1.8} />
                          <span className="truncate">{n.label}</span>
                          {n.badge !== undefined && Number(n.badge) > 0 ? (
                            <span className="ml-auto rounded-md bg-[var(--fy-950)] px-1.5 py-0.5 text-[10px] font-semibold text-[#f0f7f2]">{n.badge}</span>
                          ) : null}
                        </button>
                      </li>
                    );
                  })}
                </ul>
              </nav>
            ))}
            {onLogout ? (
              <div className="mt-2 border-t border-[var(--border)] pt-2">
                <button
                  type="button"
                  onClick={() => {
                    setOpen(false);
                    onLogout();
                  }}
                  className="fy-focus-in flex h-11 w-full items-center gap-3 rounded-[14px] px-3 text-left text-[14.5px] font-medium text-[var(--fy-rose)] hover:bg-[var(--fy-rose-bg)]"
                >
                  <LogOut className="h-5 w-5 flex-none" strokeWidth={1.8} />
                  Sign out
                </button>
              </div>
            ) : null}
          </motion.div>
        ) : null}
      </AnimatePresence>
      <nav
        aria-label="Primary"
        className="fixed inset-x-0 bottom-0 z-40 flex justify-center px-3 pb-[max(0.75rem,var(--fy-safe-bottom))] pt-2 sm:px-4"
        style={{
          paddingLeft: "max(0.75rem, var(--fy-safe-left))",
          paddingRight: "max(0.75rem, var(--fy-safe-right))",
        }}
      >
        <ul className="grid w-full max-w-[380px] grid-cols-4 gap-1 rounded-full bg-[var(--card)] p-1.5 shadow-[0_0_0_1px_var(--border),0_18px_40px_-14px_rgb(19_26_21/0.35)] sm:max-w-[500px]">
          {primaryItems.map((n) => {
            const on = n.id === activeNavId;
            const Icon = n.icon;
            return (
              <li key={n.id}>
                <button type="button" disabled={n.disabled} aria-current={on ? "page" : undefined} onClick={() => onNavigate(n.id)} className={cell(on)}>
                  {on ? pill : null}
                  <span className="relative">
                    <Icon className="h-5 w-5" strokeWidth={1.8} />
                    {n.badge !== undefined && Number(n.badge) > 0 ? (
                      <span className="absolute -right-3 -top-1.5 rounded-md bg-[var(--fy-950)] px-1 text-[9.5px] leading-[14px] text-[#f0f7f2] shadow-[0_0_0_2px_var(--card)]">
                        {n.badge}
                      </span>
                    ) : null}
                  </span>
                  <span className="relative truncate max-w-full px-1">{n.shortLabel || n.label}</span>
                </button>
              </li>
            );
          })}
          <li>
            <button
              ref={moreRef}
              type="button"
              aria-haspopup="dialog"
              aria-expanded={open}
              aria-controls={open ? sheetId : undefined}
              onClick={() => setOpen((o) => !o)}
              className={cell(moreOn)}
            >
              {moreOn ? pill : null}
              <Ellipsis className="relative h-5 w-5" strokeWidth={1.8} />
              <span className="relative">More</span>
            </button>
          </li>
        </ul>
      </nav>
    </div>
  );
}

function ShellTray({
  notes,
  onReadAll,
  onOpen,
  onClose,
  bellRef,
}: {
  notes: FernlyNotice[];
  onReadAll?: () => void;
  onOpen?: (n: FernlyNotice) => void;
  onClose: () => void;
  bellRef: RefObject<HTMLButtonElement | null>;
}) {
  const ref = useRef<HTMLDivElement | null>(null);
  useEffect(() => {
    const away = (e: PointerEvent) => {
      if (!ref.current?.contains(e.target as Node) && !bellRef.current?.contains(e.target as Node)) onClose();
    };
    const key = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        onClose();
        bellRef.current?.focus();
      }
    };
    document.addEventListener("pointerdown", away);
    document.addEventListener("keydown", key);
    return () => {
      document.removeEventListener("pointerdown", away);
      document.removeEventListener("keydown", key);
    };
  }, [onClose, bellRef]);

  return (
    <motion.div
      ref={ref}
      role="dialog"
      aria-label="Notifications"
      initial={{ opacity: 0, scale: 0.92, y: -8 }}
      animate={{ opacity: 1, scale: 1, y: 0 }}
      exit={{ opacity: 0, scale: 0.96, y: -4, transition: { duration: 0.15 } }}
      transition={{ type: "spring", bounce: 0, duration: 0.4 }}
      className="fy-scroll fixed inset-x-3 top-[calc(72px+var(--fy-safe-top))] z-50 max-h-[calc(100dvh-96px-var(--fy-safe-top)-var(--fy-safe-bottom))] origin-top-right overflow-y-auto rounded-[20px] bg-[var(--card)] p-4 shadow-[var(--fy-pop)] sm:absolute sm:inset-x-auto sm:right-[-8px] sm:top-[calc(100%+12px)] sm:w-[360px]"
    >
      <div className="mb-2.5 flex items-center justify-between">
        <p className="font-semibold">Notifications</p>
        {onReadAll && notes.some((n) => n.unread) ? (
          <button type="button" onClick={onReadAll} className="fy-focus rounded-md text-[13px] font-semibold text-[var(--fy-text)] hover:underline hover:underline-offset-[3px]">
            Mark all read
          </button>
        ) : null}
      </div>
      {notes.length === 0 ? (
        <p className="py-4 text-center text-sm text-[var(--muted-foreground)]">You're all caught up.</p>
      ) : (
        <ul className="fy-scroll grid max-h-[320px] gap-1 overflow-y-auto">
          {notes.map((n, i) => (
            <motion.li key={n.id} initial={{ opacity: 0, x: 10 }} animate={{ opacity: 1, x: 0 }} transition={{ delay: 0.03 + i * 0.03, duration: 0.25, ease: E_OUT }}>
              <button
                type="button"
                onClick={() => {
                  onOpen?.(n);
                  onClose();
                }}
                className={`fy-focus flex w-full items-start gap-3 rounded-[14px] p-2.5 text-left text-[13.5px] leading-[1.4] text-[var(--muted-foreground)] transition-colors hover:bg-[var(--muted)] ${
                  n.unread ? "bg-[var(--fy-soft)]" : ""
                }`}
              >
                <FernlyAvatar name={n.actor} tint={n.actorTint ?? "#cdeccf"} size={36} />
                <span className="min-w-0">
                  <b className="font-semibold text-[var(--foreground)]">{n.actor}</b> {n.verb}{" "}
                  <b className="font-semibold text-[var(--foreground)]">{n.what}</b> {n.tail ?? ""}
                  <span className="mt-0.5 block text-xs text-[var(--fy-faint)]">{n.ago}</span>
                </span>
              </button>
            </motion.li>
          ))}
        </ul>
      )}
    </motion.div>
  );
}

export interface FernlyAppShellProps {
  workspaceName: string;
  workspaceBadge?: string;
  logoSrc?: string;
  navGroups: FernlyNavGroup[];
  activeNavId: string;
  onNavigate: (id: string) => void;
  sidebarSummary?: FernlySidebarSummary;
  user: {
    name: string;
    subtitle?: string;
    tint?: string;
    onProfileClick?: () => void;
    onLogout?: () => void;
  };
  theme: FernlyTheme;
  onThemeChange: (t: FernlyTheme) => void;
  accent?: string;
  search?: {
    value: string;
    onChange: (v: string) => void;
    placeholder?: string;
  };
  notifications?: FernlyNotice[];
  onMarkAllRead?: () => void;
  onNoticeClick?: (n: FernlyNotice) => void;
  extraNotificationNode?: ReactNode;
  toolbarActions?: ReactNode;
  banner?: ReactNode;
  toastMessage?: { id: number; msg: string } | null;
  className?: string;
  children: ReactNode;
}

export function FernlyAppShell({
  workspaceName,
  workspaceBadge,
  logoSrc,
  navGroups,
  activeNavId,
  onNavigate,
  sidebarSummary,
  user,
  theme,
  onThemeChange,
  accent = "#1d7347",
  search,
  notifications,
  onMarkAllRead,
  onNoticeClick,
  extraNotificationNode,
  toolbarActions,
  banner,
  toastMessage,
  className = "",
  children,
}: FernlyAppShellProps) {
  const [tray, setTray] = useState(false);
  const bellRef = useRef<HTMLButtonElement | null>(null);
  const mainRef = useRef<HTMLElement | null>(null);
  const dark = theme === "dark";
  const unreadCount = notifications ? notifications.filter((n) => n.unread).length : 0;

  const handleNav = useCallback(
    (id: string) => {
      setTray(false);
      onNavigate(id);
      mainRef.current?.scrollTo({ top: 0 });
    },
    [onNavigate],
  );

  const rootStyle = { "--fy-a": accent } as CSSProperties;

  return (
    <MotionConfig reducedMotion="user">
      <div className={`fy-root ${dark ? "fy-dark" : ""} w-full ${className}`} style={rootStyle}>
        <style>{FERNLY_SHELL_STYLE}</style>
        <div
          className="fy-app-viewport w-full max-w-none min-w-0 gap-2.5 p-2 sm:gap-3 sm:p-3 lg:gap-[14px] lg:p-[14px]"
          style={{
            paddingTop: "max(0.5rem, var(--fy-safe-top))",
            paddingRight: "max(0.5rem, var(--fy-safe-right))",
            paddingLeft: "max(0.5rem, var(--fy-safe-left))",
          }}
        >
          <ShellSidebar
            navGroups={navGroups}
            activeNavId={activeNavId}
            onNavigate={handleNav}
            workspaceName={workspaceName}
            workspaceBadge={workspaceBadge}
            logoSrc={logoSrc}
            sidebarSummary={sidebarSummary}
            onLogout={user.onLogout}
          />

          <div className="flex min-w-0 flex-1 flex-col gap-2.5 sm:gap-[14px] lg:min-h-0">
            <motion.header
              initial={{ opacity: 0, y: -12 }}
              animate={{ opacity: 1, y: 0 }}
              transition={{ duration: 0.5, ease: E_OUT, delay: 0.05 }}
              className="relative z-30 flex items-center gap-2 rounded-[22px] bg-[var(--muted)] p-2.5 sm:gap-3 sm:rounded-[26px] sm:px-4 sm:py-3"
            >
              <span className="grid h-10 w-10 flex-none place-items-center lg:hidden" title={workspaceName}>
                {logoSrc ? (
                  <img src={logoSrc} alt={workspaceName} className="h-8 w-8 rounded-xl object-contain" />
                ) : (
                  <FernlyLogo className="h-8 w-8 text-[var(--fy-mark)]" />
                )}
              </span>

              {search ? (
                <form role="search" className="relative min-w-0 flex-1 sm:max-w-[360px]" onSubmit={(e) => e.preventDefault()}>
                  <Search className="pointer-events-none absolute left-3.5 top-1/2 h-[18px] w-[18px] -translate-y-1/2 text-[var(--foreground)] sm:left-4 sm:h-5 sm:w-5" aria-hidden="true" />
                  <input
                    type="search"
                    autoComplete="off"
                    value={search.value}
                    onChange={(e) => search.onChange(e.target.value)}
                    onKeyDown={(e) => {
                      if (e.key === "Escape") search.onChange("");
                    }}
                    placeholder={search.placeholder ?? "Search"}
                    className="h-10 w-full rounded-full border-0 bg-[var(--card)] pl-10 pr-4 text-[14.5px] text-[var(--foreground)] outline-none placeholder:text-[var(--fy-faint)] focus-visible:shadow-[0_0_0_3px_var(--muted),0_0_0_5px_var(--fy-600)] sm:h-12 sm:pl-12 [&::-webkit-search-cancel-button]:hidden"
                  />
                </form>
              ) : (
                <div className="min-w-0 flex-1">
                  <span className="block truncate text-sm font-semibold text-[var(--foreground)] lg:hidden">{workspaceName}</span>
                </div>
              )}

              <div className="ml-auto flex items-center gap-1.5 sm:gap-2.5">
                {toolbarActions}

                <motion.button
                  type="button"
                  whileHover={{ y: -2 }}
                  onClick={() => onThemeChange(dark ? "light" : "dark")}
                  aria-label={dark ? "Switch to light theme" : "Switch to dark theme"}
                  className="fy-focus relative grid h-10 w-10 place-items-center overflow-hidden rounded-full bg-[var(--card)] text-[var(--foreground)] sm:h-11 sm:w-11"
                >
                  <AnimatePresence mode="wait" initial={false}>
                    <motion.span key={theme} initial={{ y: 8, opacity: 0 }} animate={{ y: 0, opacity: 1 }} exit={{ y: -8, opacity: 0 }} transition={{ duration: 0.25, ease: E_OUT }}>
                      {dark ? <Sun className="h-[18px] w-[18px]" strokeWidth={1.8} /> : <Moon className="h-[18px] w-[18px]" strokeWidth={1.8} />}
                    </motion.span>
                  </AnimatePresence>
                </motion.button>

                {extraNotificationNode ? (
                  extraNotificationNode
                ) : notifications ? (
                  <div className="sm:relative">
                    <motion.button
                      ref={bellRef}
                      type="button"
                      whileHover={{ y: -2 }}
                      onClick={() => setTray((o) => !o)}
                      aria-expanded={tray}
                      aria-label={unreadCount ? `Notifications, ${unreadCount} new` : "Notifications"}
                      className="fy-focus relative grid h-10 w-10 place-items-center rounded-full bg-[var(--card)] text-[var(--foreground)] sm:h-11 sm:w-11"
                    >
                      <Bell className="h-[18px] w-[18px]" strokeWidth={1.8} />
                      {unreadCount > 0 ? (
                        <span aria-hidden="true" className="absolute right-[10px] top-[9px] h-2 w-2 rounded-full bg-[var(--fy-rose)] shadow-[0_0_0_2px_var(--card)]" />
                      ) : null}
                    </motion.button>
                    <AnimatePresence>
                      {tray ? (
                        <ShellTray
                          notes={notifications}
                          bellRef={bellRef}
                          onClose={() => setTray(false)}
                          onReadAll={onMarkAllRead}
                          onOpen={onNoticeClick}
                        />
                      ) : null}
                    </AnimatePresence>
                  </div>
                ) : null}

                <button
                  type="button"
                  onClick={user.onProfileClick}
                  aria-label={`Account settings for ${user.name}`}
                  className="fy-focus hidden items-center gap-2.5 rounded-full py-0.5 pl-0.5 pr-1.5 text-left sm:flex"
                >
                  <FernlyAvatar name={user.name} tint={user.tint ?? "#f4c9b4"} size={40} />
                  <span className="hidden xl:grid">
                    <span className="max-w-[160px] truncate text-[14.5px] font-medium leading-tight text-[var(--foreground)]">{user.name}</span>
                    {user.subtitle ? <span className="max-w-[160px] truncate text-[12px] text-[var(--muted-foreground)]">{user.subtitle}</span> : null}
                  </span>
                </button>
              </div>
            </motion.header>

            {banner ? <div className="shrink-0">{banner}</div> : null}

            <main
              ref={(el: HTMLElement | null) => {
                mainRef.current = el;
              }}
              className="fy-scroll min-w-0 flex-1 rounded-[22px] bg-[var(--muted)] px-3 pb-[calc(6.75rem+var(--fy-safe-bottom))] pt-4 sm:rounded-[26px] sm:px-[22px] sm:pt-5 lg:min-h-0 lg:overflow-y-auto lg:pb-[22px] lg:pt-6"
            >
              {children}
            </main>
          </div>
        </div>

        <ShellTabBar navGroups={navGroups} activeNavId={activeNavId} onNavigate={handleNav} onLogout={user.onLogout} />

        <div aria-live="polite" className="pointer-events-none fixed inset-x-0 bottom-[calc(84px+var(--fy-safe-bottom))] z-[70] flex justify-center px-4 lg:bottom-[max(1.5rem,var(--fy-safe-bottom))]">
          <AnimatePresence>
            {toastMessage ? (
              <motion.p
                key={toastMessage.id}
                initial={{ opacity: 0, y: 18, scale: 0.96 }}
                animate={{ opacity: 1, y: 0, scale: 1 }}
                exit={{ opacity: 0, y: 10, transition: { duration: 0.25, ease: E_IN } }}
                transition={{ type: "spring", bounce: 0, duration: 0.4 }}
                className="max-w-full rounded-full bg-[var(--fy-950)] px-[18px] py-3 text-sm font-medium text-[#f1f8f3] shadow-[0_16px_40px_-14px_rgb(13_58_35/0.6)]"
              >
                {toastMessage.msg}
              </motion.p>
            ) : null}
          </AnimatePresence>
        </div>
      </div>
    </MotionConfig>
  );
}
