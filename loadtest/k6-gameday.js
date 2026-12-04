import http from "k6/http";

export const options = {
  scenarios: {
    gameday: {
      executor: "constant-arrival-rate",
      rate: 10,
      timeUnit: "1s",
      duration: "30m",
      preAllocatedVUs: 20,
      maxVUs: 100,
    },
  },
};

export default function () {
  http.post(
    __ENV.URL,
    JSON.stringify({ eventId: "gameday", seats: 1, email: "gameday@example.com" }),
    {
      headers: {
        "content-type": "application/json",
        "Idempotency-Key": `gd-${__VU}-${__ITER}-${Date.now()}`,
      },
    },
  );
}
