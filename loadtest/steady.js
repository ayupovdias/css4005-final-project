import http from "k6/http";
import { check } from "k6";

const BASE = __ENV.BASE_URL;
const JSON_HEADERS = { headers: { "Content-Type": "application/json" } };

export const options = {
  insecureSkipTLSVerify: true,
  scenarios: {
    steady: {
      executor: "ramping-arrival-rate",
      startRate: 5,
      timeUnit: "1s",
      preAllocatedVUs: 40,
      maxVUs: 200,
      stages: [
        { target: Number(__ENV.RATE || 60), duration: "2m" },
        { target: Number(__ENV.RATE || 60), duration: __ENV.HOLD || "10m" },
        { target: 2, duration: "2m" },
      ],
    },
  },
  thresholds: {
    http_req_failed: ["rate<0.01"],
    http_req_duration: ["p(95)<1000"],
  },
};

export function setup() {
  const body = JSON.stringify({ title: "Load test topic", description: "created by the k6 steady test" });
  const res = http.post(`${BASE}/api/items`, body, JSON_HEADERS);
  return { id: res.json("id") };
}

export default function (data) {
  const pick = Math.random();
  let res;
  if (pick < 0.8) {
    res = http.get(`${BASE}/api/items?limit=20`);
  } else if (pick < 0.95) {
    res = http.get(`${BASE}/api/items/${data.id}`);
  } else {
    const body = JSON.stringify({ title: `Topic ${Date.now()}`, description: "steady traffic" });
    res = http.post(`${BASE}/api/items`, body, JSON_HEADERS);
  }
  check(res, { "status is 2xx": (r) => r.status >= 200 && r.status < 300 });
}
