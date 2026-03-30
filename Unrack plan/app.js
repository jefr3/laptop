const REQUIRED_COLUMNS = [
  "serverId",
  "hardware_profile",
  "sales_product_category",
  "datacenter_building",
  "rack"
];

const PLANNED_KEY = "unrack_planned_server_ids";

const state = {
  rows: [],
  filtered: [],
  planned: new Set(JSON.parse(localStorage.getItem(PLANNED_KEY) || "[]"))
};

const collator = new Intl.Collator("fr", { numeric: true, sensitivity: "base" });

const el = {
  fileInput: document.getElementById("fileInput"),
  categoryFilters: document.getElementById("categoryFilters"),
  sizeFilters: document.getElementById("sizeFilters"),
  dcFilters: document.getElementById("dcFilters"),
  serversPerList: document.getElementById("serversPerList"),
  listCount: document.getElementById("listCount"),
  sortMode: document.getElementById("sortMode"),
  previewBtn: document.getElementById("previewBtn"),
  generateBtn: document.getElementById("generateBtn"),
  clearPlannedBtn: document.getElementById("clearPlannedBtn"),
  message: document.getElementById("message"),
  listsOutput: document.getElementById("listsOutput"),
  eligibleTableBody: document.getElementById("eligibleTableBody"),
  metricRows: document.getElementById("metricRows"),
  metricEligible: document.getElementById("metricEligible"),
  metricPlanned: document.getElementById("metricPlanned"),
  loadStatus: document.getElementById("loadStatus")
};

init();

function init() {
  bindEvents();
  updateMetrics();
  setMessage("Chargez un extract pour commencer.", "warn");
}

function bindEvents() {
  el.fileInput.addEventListener("change", onFileChange);
  el.previewBtn.addEventListener("click", onPreview);
  el.generateBtn.addEventListener("click", onGenerate);
  el.clearPlannedBtn.addEventListener("click", onResetPlanned);
}

async function onFileChange(event) {
  const file = event.target.files?.[0];
  if (!file) {
    return;
  }

  if (typeof XLSX === "undefined") {
    setMessage("La librairie XLSX n'est pas disponible. Verifiez la connexion internet.", "err");
    return;
  }

  try {
    const data = await file.arrayBuffer();
    const workbook = XLSX.read(data, { type: "array" });
    const firstSheetName = workbook.SheetNames[0];
    const sheet = workbook.Sheets[firstSheetName];
    const jsonRows = XLSX.utils.sheet_to_json(sheet, { defval: "" });

    validateColumns(jsonRows);

    state.rows = jsonRows
      .map(normalizeRow)
      .filter((row) => row.serverId);

    buildFilterOptions();
    state.filtered = applyFilters();
    renderEligibleTable(state.filtered);
    updateMetrics();

    el.loadStatus.textContent = `Extract charge: ${file.name}`;
    setMessage(`Extract charge avec ${state.rows.length} lignes valides.`, "ok");
  } catch (err) {
    setMessage(`Erreur de lecture: ${err.message}`, "err");
  }
}

function validateColumns(rows) {
  if (!rows.length) {
    throw new Error("Le fichier est vide.");
  }

  const columns = Object.keys(rows[0]);
  const missing = REQUIRED_COLUMNS.filter((c) => !columns.includes(c));
  if (missing.length) {
    throw new Error(`Colonnes manquantes: ${missing.join(", ")}`);
  }
}

function normalizeRow(row) {
  const serverId = String(row.serverId || "").trim();
  const hardwareProfile = String(row.hardware_profile || "").trim();
  const productCategory = String(row.sales_product_category || "").trim();
  const datacenter = String(row.datacenter_building || "").trim();
  const rack = String(row.rack || "").trim();

  return {
    serverId,
    hardware_profile: hardwareProfile,
    sales_product_category: productCategory,
    datacenter_building: datacenter,
    rack,
    sizeU: extractSizeU(hardwareProfile)
  };
}

function extractSizeU(hardwareProfile) {
  const match = hardwareProfile.match(/(\d+(?:[.,]\d+)?)\s*U/i);
  if (!match) {
    return "n/a";
  }
  return `${match[1].replace(",", ".")}U`;
}

function buildFilterOptions() {
  renderCheckboxGroup(
    el.categoryFilters,
    uniqueValues(state.rows, "sales_product_category"),
    "category"
  );

  renderCheckboxGroup(
    el.sizeFilters,
    uniqueValues(state.rows, "sizeU"),
    "size"
  );

  renderCheckboxGroup(
    el.dcFilters,
    uniqueValues(state.rows, "datacenter_building"),
    "dc"
  );

  [el.categoryFilters, el.sizeFilters, el.dcFilters].forEach((root) => {
    root.querySelectorAll("input[type='checkbox']").forEach((box) => {
      box.addEventListener("change", onPreview);
    });
  });
}

function renderCheckboxGroup(root, values, groupName) {
  root.innerHTML = "";
  if (!values.length) {
    root.innerHTML = '<p class="hint">Aucune valeur detectee.</p>';
    return;
  }

  const selectAllId = `${groupName}-all`;
  const wrapper = document.createElement("label");
  wrapper.className = "check-item";
  wrapper.innerHTML = `<input id="${selectAllId}" type="checkbox" checked /> <strong>Tout</strong>`;
  root.appendChild(wrapper);

  values.forEach((value) => {
    const item = document.createElement("label");
    item.className = "check-item";
    item.innerHTML = `<input type="checkbox" data-group="${groupName}" value="${escapeHtml(value)}" checked /> ${escapeHtml(value)}`;
    root.appendChild(item);
  });

  const selectAll = root.querySelector(`#${CSS.escape(selectAllId)}`);
  const itemBoxes = [...root.querySelectorAll(`input[data-group='${groupName}']`)];

  selectAll.addEventListener("change", () => {
    itemBoxes.forEach((b) => {
      b.checked = selectAll.checked;
    });
    onPreview();
  });

  itemBoxes.forEach((box) => {
    box.addEventListener("change", () => {
      const allChecked = itemBoxes.every((b) => b.checked);
      selectAll.checked = allChecked;
    });
  });
}

function onPreview() {
  if (!state.rows.length) {
    setMessage("Chargez un extract avant de lancer la previsualisation.", "warn");
    return;
  }

  state.filtered = applyFilters();
  renderEligibleTable(state.filtered);
  updateMetrics();
  setMessage(`${state.filtered.length} serveurs eligibles apres filtres.`, "ok");
}

function applyFilters() {
  const selectedCategories = getCheckedValues(el.categoryFilters, "category");
  const selectedSizes = getCheckedValues(el.sizeFilters, "size");
  const selectedDCs = getCheckedValues(el.dcFilters, "dc");

  const sorted = [...state.rows].sort((a, b) => compareRows(a, b));

  return sorted.filter((row) => {
    const catOk = !selectedCategories.length || selectedCategories.includes(row.sales_product_category);
    const sizeOk = !selectedSizes.length || selectedSizes.includes(row.sizeU);
    const dcOk = !selectedDCs.length || selectedDCs.includes(row.datacenter_building);
    return catOk && sizeOk && dcOk;
  });
}

function compareRows(a, b) {
  const rackCmp = collator.compare(a.rack, b.rack);
  if (rackCmp !== 0) {
    return rackCmp;
  }

  if (el.sortMode.value === "rackThenId") {
    return collator.compare(a.serverId, b.serverId);
  }

  return 0;
}

function getCheckedValues(root, groupName) {
  return [...root.querySelectorAll(`input[data-group='${groupName}']:checked`)].map((c) => c.value);
}

function onGenerate() {
  if (!state.rows.length) {
    setMessage("Aucun extract charge.", "warn");
    return;
  }

  const perList = Number(el.serversPerList.value);
  const listCount = Number(el.listCount.value);

  if (!Number.isInteger(perList) || perList <= 0 || !Number.isInteger(listCount) || listCount <= 0) {
    setMessage("Les nombres doivent etre des entiers > 0.", "err");
    return;
  }

  const eligibleNotPlanned = state.filtered.filter((row) => !state.planned.has(row.serverId));
  const needed = perList * listCount;

  if (eligibleNotPlanned.length < needed) {
    setMessage(
      `Pas assez de serveurs non planifies. Necessaire: ${needed}, disponibles: ${eligibleNotPlanned.length}.`,
      "err"
    );
    return;
  }

  const picked = eligibleNotPlanned.slice(0, needed);
  const lists = [];

  for (let i = 0; i < listCount; i += 1) {
    const start = i * perList;
    lists.push(picked.slice(start, start + perList));
  }

  lists.flat().forEach((row) => state.planned.add(row.serverId));
  persistPlanned();

  renderLists(lists);
  renderEligibleTable(state.filtered);
  updateMetrics();

  setMessage(
    `${listCount} liste(s) generee(s), ${needed} serveurs marques comme planifies (anti-doublon actif).`,
    "ok"
  );
}

function renderLists(lists) {
  el.listsOutput.innerHTML = "";

  lists.forEach((items, index) => {
    const card = document.createElement("article");
    card.className = "list-card";

    const title = document.createElement("h3");
    title.textContent = `Liste ${index + 1} (${items.length} serveurs)`;

    const textArea = document.createElement("textarea");
    textArea.readOnly = true;
    textArea.value = items
      .map((row) => `${row.serverId};${row.rack};${row.hardware_profile};${row.sales_product_category};${row.datacenter_building}`)
      .join("\n");

    const btn = document.createElement("button");
    btn.className = "btn ghost";
    btn.textContent = "Copier";
    btn.addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(textArea.value);
        setMessage(`Liste ${index + 1} copiee dans le presse-papiers.`, "ok");
      } catch (err) {
        setMessage(`Copie impossible: ${err.message}`, "err");
      }
    });

    card.appendChild(title);
    card.appendChild(textArea);
    card.appendChild(btn);
    el.listsOutput.appendChild(card);
  });
}

function renderEligibleTable(rows) {
  const maxRows = 400;
  const data = rows.slice(0, maxRows);
  el.eligibleTableBody.innerHTML = "";

  data.forEach((row) => {
    const tr = document.createElement("tr");
    if (state.planned.has(row.serverId)) {
      tr.classList.add("planned");
    }

    tr.innerHTML = `
      <td>${escapeHtml(row.rack)}</td>
      <td>${escapeHtml(row.serverId)}</td>
      <td>${escapeHtml(row.hardware_profile)}</td>
      <td>${escapeHtml(row.sizeU)}</td>
      <td>${escapeHtml(row.sales_product_category)}</td>
      <td>${escapeHtml(row.datacenter_building)}</td>
      <td>${state.planned.has(row.serverId) ? "deja planifie" : "disponible"}</td>
    `;

    el.eligibleTableBody.appendChild(tr);
  });
}

function onResetPlanned() {
  if (!state.planned.size) {
    setMessage("Aucun historique planifie a reinitialiser.", "warn");
    return;
  }

  const confirmed = window.confirm("Supprimer tout l'historique des serverId planifies ?");
  if (!confirmed) {
    return;
  }

  state.planned.clear();
  persistPlanned();
  renderEligibleTable(state.filtered);
  updateMetrics();
  setMessage("Historique planifie reinitialise.", "ok");
}

function persistPlanned() {
  localStorage.setItem(PLANNED_KEY, JSON.stringify([...state.planned]));
}

function uniqueValues(rows, key) {
  const values = new Set();
  rows.forEach((r) => {
    const value = String(r[key] || "").trim();
    if (value) {
      values.add(value);
    }
  });
  return [...values].sort((a, b) => collator.compare(a, b));
}

function updateMetrics() {
  el.metricRows.textContent = String(state.rows.length);
  el.metricEligible.textContent = String(state.filtered.length);
  el.metricPlanned.textContent = String(state.planned.size);
}

function setMessage(text, type) {
  el.message.className = `message ${type}`;
  el.message.textContent = text;
}

function escapeHtml(value) {
  return String(value)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#039;");
}
