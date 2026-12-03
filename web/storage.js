(() => {
  function open() {
    return new Promise((resolve, reject) => {
      const request = indexedDB.open('wheres-my-money', 1);
      request.onupgradeneeded = () => request.result.createObjectStore('ledger');
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
  }

  async function transact(mode, operation) {
    const db = await open();
    try {
      return await new Promise((resolve, reject) => {
        const transaction = db.transaction('ledger', mode);
        const store = transaction.objectStore('ledger');
        const request = store.get('current');
        let result;
        request.onsuccess = () => { result = operation(store, request.result ?? null); };
        transaction.oncomplete = () => resolve(result);
        transaction.onabort = () => reject(transaction.error ?? new Error('Storage unavailable'));
      });
    } finally { db.close(); }
  }

  window.moneyStorage = {
    read: () => transact('readonly', (_, current) => current),
    write: (previous, data) => transact('readwrite', (store, current) => {
      if (current !== previous) return false;
      store.put(data, 'current');
      return true;
    })
  };
})();