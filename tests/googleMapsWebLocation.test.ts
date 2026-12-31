import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const root = process.cwd();

describe('OrderBhojan Web Google Maps integration', () => {
  it('wires interactive Google Maps JS loader, draggable marker, and reverse geocoding in MapPinPicker', () => {
    const src = fs.readFileSync(path.join(root, 'src/features/location/ui/MapPinPicker.tsx'), 'utf8');
    assert.match(src, /loadGoogleMapsJsApi/);
    assert.match(src, /draggable:\s*true/);
    assert.match(src, /reverseGeocode/);
    assert.match(src, /Use GPS for pin/);
  });

  it('wires Places Autocomplete session tokens into LocationSelectorSheet', () => {
    const src = fs.readFileSync(path.join(root, 'src/features/location/ui/LocationSelectorSheet.tsx'), 'utf8');
    assert.match(src, /autocompleteLocation/);
    assert.match(src, /fetchPlaceDetails/);
    assert.match(src, /sessionTokenRef/);
  });

  it('wires TrackingRouteMap into OrderBhojanTrackingPage without fabricating rider GPS', () => {
    const page = fs.readFileSync(path.join(root, 'src/presentation/tracking/OrderBhojanTrackingPage.tsx'), 'utf8');
    const map = fs.readFileSync(path.join(root, 'src/presentation/tracking/TrackingRouteMap.tsx'), 'utf8');
    assert.match(page, /TrackingRouteMap/);
    assert.match(map, /computeDeliveryRoute/);
    assert.match(map, /isValidPair/);
  });
});
