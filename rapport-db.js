const DB_NAME = 'tech_upgrade_db';
const DB_VERSION = 1;
const REPORTS_STORE = 'reports';
const DRAFTS_STORE = 'drafts';

function openDatabase() {
    return new Promise((resolve, reject) => {
        const request = indexedDB.open(DB_NAME, DB_VERSION);

        request.onupgradeneeded = () => {
            const db = request.result;

            if (!db.objectStoreNames.contains(REPORTS_STORE)) {
                const reports = db.createObjectStore(REPORTS_STORE, { keyPath: 'id', autoIncrement: true });
                reports.createIndex('soumis_le', 'soumis_le', { unique: false });
                reports.createIndex('date', 'date', { unique: false });
                reports.createIndex('technicien', 'technicien', { unique: false });
            }

            if (!db.objectStoreNames.contains(DRAFTS_STORE)) {
                db.createObjectStore(DRAFTS_STORE, { keyPath: 'id' });
            }
        };

        request.onsuccess = () => resolve(request.result);
        request.onerror = () => reject(request.error);
    });
}

function runTransaction(storeName, mode, operation) {
    return openDatabase().then((db) => {
        return new Promise((resolve, reject) => {
            const tx = db.transaction(storeName, mode);
            const store = tx.objectStore(storeName);
            const req = operation(store);

            req.onsuccess = () => resolve(req.result);
            req.onerror = () => reject(req.error);
            tx.oncomplete = () => db.close();
            tx.onerror = () => reject(tx.error);
        });
    });
}

export function saveReport(report) {
    return runTransaction(REPORTS_STORE, 'readwrite', (store) => {
        return store.add(report);
    });
}

export function getAllReports() {
    return runTransaction(REPORTS_STORE, 'readonly', (store) => {
        return store.getAll();
    }).then((reports) => {
        return reports.sort((a, b) => {
            const aTime = new Date(a.soumis_le || 0).getTime();
            const bTime = new Date(b.soumis_le || 0).getTime();
            return bTime - aTime;
        });
    });
}

export function deleteReport(id) {
    return runTransaction(REPORTS_STORE, 'readwrite', (store) => {
        return store.delete(Number(id));
    });
}

export function clearReports() {
    return runTransaction(REPORTS_STORE, 'readwrite', (store) => {
        return store.clear();
    });
}

export function saveDraft(id, data) {
    return runTransaction(DRAFTS_STORE, 'readwrite', (store) => {
        return store.put({ id, data, updatedAt: new Date().toISOString() });
    });
}

export function loadDraft(id) {
    return runTransaction(DRAFTS_STORE, 'readonly', (store) => {
        return store.get(id);
    }).then((item) => item?.data || null);
}

export function deleteDraft(id) {
    return runTransaction(DRAFTS_STORE, 'readwrite', (store) => {
        return store.delete(id);
    });
}
