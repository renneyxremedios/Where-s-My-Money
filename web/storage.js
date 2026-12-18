(() => {
  function open() {
    return new Promise((resolve, reject) => {
      const request = indexedDB.open('wheres-my-money', 1);
      request.onupgradeneeded = () => request.result.createObjectStore('ledger');
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
  }

  async function transact(mode, operation, key = 'current') {
    const db = await open();
    try {
      return await new Promise((resolve, reject) => {
        const transaction = db.transaction('ledger', mode);
        const store = transaction.objectStore('ledger');
        const request = store.get(key);
        let result;
        request.onsuccess = () => { result = operation(store, request.result ?? null); };
        transaction.oncomplete = () => resolve(result);
        transaction.onabort = () => reject(transaction.error ?? new Error('Storage unavailable'));
      });
    } finally { db.close(); }
  }

  window.moneyStorage = {
    async readAccounts(scope) {
      const data = await transact('readonly', (_, value) => value, scope);
      if (!data) return [null, null];
      const plain = await crypto.subtle.decrypt({
        name: 'AES-GCM', iv: data.iv, additionalData: new TextEncoder().encode(scope)
      }, data.key, data.ciphertext);
      return [data.version, new TextDecoder().decode(plain)];
    },
    async writeAccounts(scope, expected, value) {
      const key = await crypto.subtle.generateKey({name:'AES-GCM',length:256}, false, ['encrypt','decrypt']);
      const iv = crypto.getRandomValues(new Uint8Array(12));
      const ciphertext = await crypto.subtle.encrypt({
        name:'AES-GCM', iv, additionalData:new TextEncoder().encode(scope)
      }, key, new TextEncoder().encode(value));
      const version = crypto.randomUUID();
      return transact('readwrite', (store, current) => {
        if ((current?.version ?? null) !== expected) return false;
        store.put({key, iv, ciphertext, version}, scope);
        return true;
      }, scope);
    },
    read: () => transact('readonly', (_, current) => current),
    write: (previous, data) => transact('readwrite', (store, current) => {
      if (current !== previous) return false;
      store.put(data, 'current');
      return true;
    })
  };
})();
