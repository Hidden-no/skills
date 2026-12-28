export class ConflictError extends Error {}

export function memoryStore() {
  const docs = new Map();

  return {
    async get(id) {
      const { data = null, ver = 0 } = docs.get(id) ?? {};
      return { data: structuredClone(data), ver };
    },

    async put(id, data, { ifVer } = {}) {
      const ver = docs.get(id)?.ver ?? 0;
      if (ifVer !== undefined && ifVer !== ver) throw new ConflictError(`${id} はほかの処理が書いた`);
      docs.set(id, { data: structuredClone(data), ver: ver + 1 });
      return { ver: ver + 1 };
    },
  };
}
