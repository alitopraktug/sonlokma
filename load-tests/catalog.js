import { check, sleep } from 'k6';
import http from 'k6/http';

const baseUrl = __ENV.SONLOKMA_BASE_URL || 'http://127.0.0.1:3000';
const accessToken = __ENV.SONLOKMA_ACCESS_TOKEN;
const neighborhoodId = '1173e935-c9ab-42e8-8217-5cbc64aa1158';

if (!/^http:\/\/(?:127\.0\.0\.1|localhost)(?::\d{1,5})?$/.test(baseUrl)) {
  throw new Error('Set SONLOKMA_BASE_URL to your local benchmark API origin.');
}
if (!accessToken) throw new Error('Set SONLOKMA_ACCESS_TOKEN to a local test user access token.');

export const options = {
  scenarios: {
    catalog: { executor: 'constant-vus', vus: 10, duration: '30s' },
  },
  thresholds: {
    http_req_failed: ['rate<0.01'],
    checks: ['rate>0.99'],
    'http_req_duration{endpoint:neighborhoods}': ['p(95)<500'],
    'http_req_duration{endpoint:nearby_packages}': ['p(95)<500'],
  },
};

function get(path, endpoint) {
  return http.get(`${baseUrl}/api/v1${path}`, {
    headers: { Authorization: `Bearer ${accessToken}` },
    tags: { endpoint },
    redirects: 0,
  });
}

function findNeighborhoods() {
  return get('/neighborhoods?city=Benchmark&q=Benchmark', 'neighborhoods');
}

function findNearbyPackages() {
  return get(`/packages/nearby?neighborhoodId=${neighborhoodId}&limit=20`, 'nearby_packages');
}

export function setup() {
  const neighborhoods = findNeighborhoods();
  const packages = findNearbyPackages();
  if (neighborhoods.status !== 200 || packages.status !== 200) {
    throw new Error(`Catalog preflight failed (neighborhoods ${neighborhoods.status}, packages ${packages.status}).`);
  }
  if (!neighborhoods.json().some((item) => item.id === neighborhoodId) || packages.json().items.length !== 20) {
    throw new Error('Load the catalog fixtures into the benchmark database before running k6.');
  }
}

export default function () {
  check(findNeighborhoods(), { 'neighborhood search returns HTTP 200': (response) => response.status === 200 });
  check(findNearbyPackages(), { 'nearby package list returns HTTP 200': (response) => response.status === 200 });
  sleep(1);
}
