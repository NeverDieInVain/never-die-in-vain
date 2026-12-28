// A Durable Object's storage, as much of it as worker.js uses, for test.mjs and local.mjs.
export class FakeStorage {
  constructor() {
    this.rows = new Map();
    this.due = null;  // the alarm, ms
  }
  async list() { return new Map([...this.rows].map(([k, v]) => [k, structuredClone(v)])); }
  async put(k, v) { this.rows.set(k, structuredClone(v)); }
  async delete(k) { return this.rows.delete(k); }
  async getAlarm() { return this.due; }
  async setAlarm(ms) { this.due = ms; }
}
