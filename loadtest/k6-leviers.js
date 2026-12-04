import http from "k6/http";
import { check } from "k6";

export const options = {
  scenarios: {
    warmup: {
      executor: "ramping-arrival-rate",
      startRate: 1,
      timeUnit: "1s",
      stages: [{ target: 10, duration: "30s" }],
      preAllocatedVUs: 10,
      maxVUs: 20,
    },
    leviers: {
      executor: "constant-arrival-rate",
      startTime: "30s",
      rate: 10,
      timeUnit: "1s",
      duration: __ENV.DUREE || "3m",
      preAllocatedVUs: 20,
      maxVUs: 100,
    },
  },
  thresholds: {
    "http_req_duration{scenario:leviers}": ["p(95)<500"],
    "http_req_failed{scenario:leviers}": ["rate<0.001"],
  },
};

export default function () {
  const response = http.post(
    __ENV.URL,
    JSON.stringify({ eventId: "leviers", seats: 1, email: "leviers@example.com" }),
    {
      headers: {
        "content-type": "application/json",
        "Idempotency-Key": `lv-${__VU}-${__ITER}-${Date.now()}`,
      },
    },
  );
  check(response, { "commande acceptée (2xx)": (res) => res.status >= 200 && res.status < 300 });
}
