import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, it } from 'node:test';

const root = process.cwd();

describe('December 29 Golden Reference Hybrid Header + Dark Marketplace', () => {
  it('OrderBhojanGoldenHeader enforces independent #FFFFFF header with #21170F text and #E87524 accent', () => {
    const header = readFileSync(join(root, 'src/presentation/shell/OrderBhojanGoldenHeader.tsx'), 'utf8');
    assert.match(header, /#FFFFFF/);
    assert.match(header, /#21170F/);
    assert.match(header, /#E87524/);
    assert.match(header, /#E8E4DE/);
    assert.match(header, /Search for biryani, dosa, curries\.\.\./);
    assert.match(header, /ob-voice-agent-open/);
    assert.match(header, /data-header-surface="light"/);
  });

  it('MarketplaceLayout mounts OrderBhojanGoldenHeader on home route above dark marketplace', () => {
    const layout = readFileSync(join(root, 'src/shared/layouts/MarketplaceLayout.tsx'), 'utf8');
    assert.match(layout, /OrderBhojanGoldenHeader/);
    assert.match(layout, /onHome \?/);
  });

  it('DiscoveryFiltersBar includes inline All | Veg | Non-Veg pill controls', () => {
    const bar = readFileSync(join(root, 'src/features/discovery/ui/DiscoveryFiltersBar.tsx'), 'utf8');
    assert.match(bar, /Dietary preference/);
    assert.match(bar, /'All'/);
    assert.match(bar, /'Veg'/);
    assert.match(bar, /'Non-Veg'/);
  });
});
