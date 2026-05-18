const resourceName = 'radahn_contract';
const DEFAULT_COMMISSION_RATE = 0.10; // 10%

// State
const state = {
    role: null,
    contract: {}
};

function freshContract(seed = {}) {
    return {
        id: null,
        sellerID: '---', buyerID: '---',
        vehicle: '', make: '', plate: '',
        price: 0, commission: 0,
        commissionRate: DEFAULT_COMMISSION_RATE,
        sellerName: null, buyerName: null,
        date: '', status: 'draft',
        ...seed
    };
}

let ui = {};
let mounted = false;
let keydownHandler = null;

function mountUI() {
    if (mounted) return;
    const wrapper = document.createElement('div');
    wrapper.innerHTML = TEMPLATE;
    document.body.appendChild(wrapper.firstElementChild);

    ui = {
        app: document.getElementById('app'),
        statusBadge: document.getElementById('contract-status'),
        roleLabel: document.getElementById('role-label'),
        date: document.getElementById('contract-date'),
        msg: document.getElementById('status-message'),
        commissionRate: document.getElementById('commission-rate-display'),
        inputs: {
            vehicle: document.getElementById('input-vehicle'),
            make: document.getElementById('input-make'),
            plate: document.getElementById('input-plate'),
            price: document.getElementById('input-price'),
            commission: document.getElementById('input-commission'),
            sellerID: document.getElementById('seller-id-val'),
            buyerID: document.getElementById('buyer-id-val'),
        },
        signatures: {
            sellerArea: document.getElementById('area-seller'),
            sellerInputContainer: document.getElementById('seller-input-container'),
            sellerInputName: document.getElementById('input-sign-seller-name'),
            sellerBtn: document.getElementById('btn-do-sign-seller'),
            sellerDisplay: document.getElementById('seller-signed-display'),
            sellerPlaceholder: document.getElementById('seller-placeholder'),

            buyerArea: document.getElementById('area-buyer'),
            buyerInputContainer: document.getElementById('buyer-input-container'),
            buyerInputName: document.getElementById('input-sign-buyer-name'),
            buyerBtn: document.getElementById('btn-do-sign-buyer'),
            buyerDisplay: document.getElementById('buyer-signed-display'),
            buyerPlaceholder: document.getElementById('buyer-placeholder'),

            intermediaryStamp: document.getElementById('sig-visual-intermediary')
        },
        controls: {
            container: document.getElementById('intermediary-controls'),
            create: document.getElementById('btn-create'),
            execute: document.getElementById('btn-execute'),
            reject: document.getElementById('btn-reject')
        }
    };

    bindPriceListener();
    ui.controls.create.onclick = () => {
        if (!ui.inputs.price.value) return notify("Debe establecer un precio de venta");
        fetchNui('createContract', {
            contractId: state.contract.id,
            price: Number(ui.inputs.price.value),
            commission: Number(ui.inputs.commission.value)
        });
    };
    ui.controls.execute.onclick = () => fetchNui('executeContract', { contractId: state.contract.id });
    ui.controls.reject.onclick = () => fetchNui('rejectContract', { contractId: state.contract.id });

    bindGlobalListeners();
    mounted = true;
}

function unmountUI() {
    if (!mounted) return;
    unbindGlobalListeners();
    const app = document.getElementById('app');
    if (app && app.parentElement) app.parentElement.removeChild(app);
    ui = {};
    mounted = false;
}

// Siempre escuchamos mensajes para lazy-load
window.addEventListener('message', messageHandler);

const TEMPLATE = `
<div class="absolute inset-0 z-10 flex items-center justify-center bg-black/40 backdrop-blur-[1px] hidden opacity-0 transition-opacity duration-300" id="app">
    <div class="contract-paper p-10 flex flex-col justify-between fade-in" id="contract-paper">
        <header class="border-b-2 border-black pb-4 mb-6 flex justify-between items-end">
            <div class="flex flex-col">
                <h1 class="text-3xl font-serif-header font-bold uppercase tracking-wider text-black">Contrato de Compraventa</h1>
                <span class="text-[10px] uppercase tracking-[0.2em] text-gray-500 font-bold mt-1">Vehículo Automotor • Gestión Privada</span>
            </div>
            <div class="text-right flex flex-col items-end gap-1">
                <div class="px-2 py-0.5 border border-black text-[10px] font-bold uppercase tracking-widest bg-gray-50" id="role-label">-</div>
                <div class="px-2 py-0.5 border border-black text-[10px] font-bold uppercase tracking-widest bg-gray-50" id="contract-status">BORRADOR</div>
                <div class="text-[10px] font-mono" id="contract-date">01/01/2024</div>
            </div>
        </header>

        <form class="flex-grow space-y-6" id="contract-form">
            <section>
                <h2 class="text-xs font-bold uppercase tracking-widest border-b border-gray-300 pb-1 mb-3 text-gray-800">I. Objeto del Contrato</h2>
                <div class="grid grid-cols-3 gap-6 bg-gray-50 p-4 border border-gray-100">
                    <div>
                        <label class="block text-[9px] font-bold uppercase mb-1 text-gray-500">Modelo</label>
                        <input type="text" name="vehicle" id="input-vehicle" class="contract-input font-bold" placeholder="..." readonly="" value="">
                    </div>
                    <div>
                        <label class="block text-[9px] font-bold uppercase mb-1 text-gray-500">Marca/Fabricante</label>
                        <input type="text" name="make" id="input-make" class="contract-input" placeholder="..." readonly="" value="">
                    </div>
                    <div>
                        <label class="block text-[9px] font-bold uppercase mb-1 text-gray-500">Matrícula</label>
                        <div class="flex items-center">
                            <span class="material-symbols-outlined text-gray-400 text-sm mr-1">pin</span>
                            <input type="text" name="plate" id="input-plate" class="contract-input font-mono uppercase" placeholder="..." readonly="" value="">
                        </div>
                    </div>
                </div>
            </section>

            <section>
                <h2 class="text-xs font-bold uppercase tracking-widest border-b border-gray-300 pb-1 mb-3 text-gray-800">II. Condiciones Económicas</h2>
                <div class="grid grid-cols-2 gap-12 px-4">
                    <div>
                        <label class="block text-[10px] font-bold uppercase mb-1 text-gray-800">Precio de Venta ($)</label>
                        <input type="number" name="price" id="input-price" class="contract-input text-lg font-bold" placeholder="0.00" value="">
                        <p class="text-[9px] text-gray-400 mt-1 italic">* Establecido por el vendedor</p>
                    </div>
                    <div>
                        <label class="block text-[10px] font-bold uppercase mb-1 text-gray-800">Honorarios de Gestión (<span id="commission-rate-display">10</span>%)</label>
                        <input type="text" name="commission" id="input-commission" class="contract-input text-lg text-gray-600" placeholder="0.00" readonly="" value="">
                        <p class="text-[9px] text-gray-400 mt-1 italic">* Calculado automáticamente</p>
                    </div>
                </div>
            </section>

            <section>
                <h2 class="text-xs font-bold uppercase tracking-widest border-b border-gray-300 pb-1 mb-3 text-gray-800">III. Intervinientes</h2>
                <div class="grid grid-cols-2 gap-12 px-4 text-gray-500">
                    <div>
                        <label class="block text-[9px] font-bold uppercase mb-1">Vendedor (Propietario)</label>
                        <div id="display-seller-id" class="border-b border-gray-200 py-1 text-sm italic">ID: <span id="seller-id-val">---</span></div>
                    </div>
                    <div>
                        <label class="block text-[9px] font-bold uppercase mb-1">Comprador (Interesado)</label>
                        <div id="display-buyer-id" class="border-b border-gray-200 py-1 text-sm italic">ID: <span id="buyer-id-val">---</span></div>
                    </div>
                </div>
            </section>

            <section class="mt-4">
                <div class="border-l-2 border-red-700 pl-4 py-2 bg-red-50/50">
                    <p class="text-[9px] text-justify leading-relaxed text-gray-700">
                        <strong>DECLARACIÓN:</strong> Al firmar, las partes aceptan la transferencia de propiedad del vehículo especificado. El pago se realizará mediante transferencia bancaria segura supervisada por la gestoría.
                    </p>
                    <p class="text-[9px] font-bold text-red-700 mt-2">
                        NOTA: El gestor percibe una parte de los honorarios aquí descritos y el resto se destina a la gestoría/empresa.
                    </p>
                </div>
            </section>
        </form>

        <footer class="mt-6 relative z-10">
            <div class="grid grid-cols-3 gap-6 text-center items-end">
                <div class="flex flex-col items-center group relative">
                    <div class="h-20 w-full border-b border-black flex flex-col justify-end pb-1 relative transition-colors hover:bg-gray-50" id="area-seller">
                        <div id="seller-input-container" class="hidden w-full flex flex-col items-center gap-1 absolute bottom-0">
                            <input type="text" id="input-sign-seller-name" class="input-signature w-full bg-transparent text-center focus:outline-none" placeholder="Escriba su Nombre y Apellido" autocomplete="off" value="">
                            <button id="btn-do-sign-seller" class="bg-black text-white text-[9px] uppercase font-bold px-4 py-1 hover:bg-gray-800 transition shadow-lg mb-[-10px] z-20">FIRMAR</button>
                        </div>
                        <div id="seller-signed-display" class="hidden text-blue-900 font-signature text-2xl rotate-[-2deg]"></div>
                        <span id="seller-placeholder" class="text-gray-300 text-[9px] uppercase tracking-widest mb-2">Pendiente</span>
                    </div>
                    <span class="text-[9px] uppercase font-bold mt-3 tracking-widest">Firma Vendedor</span>
                </div>

                <div class="flex flex-col items-center group relative">
                    <div class="h-20 w-full border-b border-black flex flex-col justify-end pb-1 relative transition-colors hover:bg-gray-50" id="area-buyer">
                        <div id="buyer-input-container" class="hidden w-full flex flex-col items-center gap-1 absolute bottom-0">
                            <input type="text" id="input-sign-buyer-name" class="input-signature w-full bg-transparent text-center focus:outline-none" placeholder="Escriba su Nombre y Apellido" autocomplete="off" value="">
                            <button id="btn-do-sign-buyer" class="bg-black text-white text-[9px] uppercase font-bold px-4 py-1 hover:bg-gray-800 transition shadow-lg mb-[-10px] z-20">FIRMAR</button>
                        </div>
                        <div id="buyer-signed-display" class="hidden text-blue-900 font-signature text-2xl rotate-[-2deg]"></div>
                        <span id="buyer-placeholder" class="text-gray-300 text-[9px] uppercase tracking-widest mb-2">Pendiente</span>
                    </div>
                    <span class="text-[9px] uppercase font-bold mt-3 tracking-widest">Firma Comprador</span>
                </div>

                <div class="flex flex-col items-center">
                    <div class="h-20 w-full flex items-center justify-center relative">
                        <div id="sig-visual-intermediary" class="hidden stamp-animation">
                            <div class="w-20 h-20 border-[3px] border-red-800 rounded-full flex items-center justify-center opacity-70 rotate-[-12deg] shadow-sm bg-white">
                                <div class="text-center text-red-800 leading-none">
                                    <span class="material-symbols-outlined text-2xl font-bold">verified</span>
                                    <div class="text-[7px] font-black uppercase mt-1">APROBADO<br>GESTORÍA</div>
                                </div>
                            </div>
                        </div>
                    </div>
                    <span class="text-[9px] uppercase font-bold mt-3 tracking-widest text-gray-500">Sello Autoridad</span>
                </div>
            </div>

            <div id="intermediary-controls" class="mt-8 flex justify-center gap-3 border-t border-gray-200 pt-4 hidden">
                <button id="btn-create" class="bg-black text-white px-6 py-2 text-xs font-bold uppercase tracking-widest hover:bg-gray-800 transition">Redactar Contrato</button>
                <button id="btn-execute" class="bg-green-700 text-white px-6 py-2 text-xs font-bold uppercase tracking-widest hover:bg-green-800 transition flex items-center gap-2 hidden"><span class="material-symbols-outlined text-sm">gavel</span> Finalizar</button>
                <button id="btn-reject" class="border border-red-300 text-red-700 px-6 py-2 text-xs font-bold uppercase tracking-widest hover:bg-red-50 transition hidden">Cancelar</button>
            </div>

            <div id="status-message" class="text-center text-[10px] text-red-600 font-bold mt-2 h-4"></div>
        </footer>

        <div class="absolute bottom-2 right-4 text-[8px] text-gray-300 font-mono tracking-widest uppercase opacity-60 select-none pointer-events-none">
            Radahn contract system
        </div>
    </div>
</div>`;

// --- LOGIC ---

// 1. Price & Commission Logic
function updateCommissionDisplay() {
    const rate = state.contract.commissionRate ?? DEFAULT_COMMISSION_RATE;
    ui.commissionRate.textContent = (rate * 100);
}

function bindPriceListener() {
    ui.inputs.price.addEventListener('input', (e) => {
        const val = parseFloat(e.target.value);
        const rate = state.contract.commissionRate ?? DEFAULT_COMMISSION_RATE;
        if (!isNaN(val)) {
            const commission = (val * rate);
            ui.inputs.commission.value = commission.toFixed(2);
            state.contract.price = val;
            state.contract.commission = commission;
        } else {
            ui.inputs.commission.value = '';
        }
    });
}

// 2. Open UI
function openUI(role, data) {
    if (!mounted) mountUI();
    ui.app.classList.remove('hidden');
    setTimeout(() => ui.app.classList.remove('opacity-0'), 50);

    state.role = role;
    state.contract = freshContract(data || {});
    render();
}

function closeUI() {
    if (!mounted || !ui.app) return;
    ui.app.classList.add('opacity-0');
    setTimeout(() => {
        ui.app.classList.add('hidden');
        fetchNui('closeUI');
        state.role = null;
        state.contract = freshContract();
        unmountUI();
    }, 300);
}

function updateState(newData) {
    state.contract = freshContract({ ...state.contract, ...newData });
    render();
}

// 3. Render
function render() {
    const c = state.contract;
    const r = state.role;
    const s = c.status;

    // Header
    ui.date.innerText = c.date;
    ui.statusBadge.innerText = s.replace('_', ' ');
    ui.statusBadge.className = `px-2 py-0.5 border border-black text-[10px] font-bold uppercase tracking-widest mb-1 ${getStatusClass(s)}`;

    if (ui.roleLabel) {
        const roleText = r === 'intermediary' ? 'GESTOR' : r === 'seller' ? 'VENDEDOR' : r === 'buyer' ? 'COMPRADOR' : '-';
        ui.roleLabel.innerText = roleText;
    }

    updateCommissionDisplay();

    // Inputs
    ui.inputs.vehicle.value = c.vehicle;
    ui.inputs.make.value = c.make;
    ui.inputs.plate.value = c.plate;
    ui.inputs.price.value = c.price;
    ui.inputs.commission.value = c.commission;
    ui.inputs.sellerID.textContent = c.sellerID;
    ui.inputs.buyerID.textContent = c.buyerID;

    // Input Access (Only Intermediary edits price in Draft)
    const isDraft = (s === 'draft');
    const canEditPrice = ((r === 'intermediary' || r === 'seller') && isDraft);
    ui.inputs.price.readOnly = !canEditPrice;
    ui.inputs.price.disabled = !canEditPrice;

    // --- Signatures Logic ---

    // Helper to render a signature block
    const renderSigBlock = (roleKey, inputContainer, display, placeholder, btn, inputName) => {
        const nameSigned = c[roleKey + 'Name']; // state.contract.sellerName
        const isMyTurn = (r === roleKey && s === 'pending_signatures' && !nameSigned);

        if (nameSigned) {
            // Already signed
            inputContainer.classList.add('hidden');
            placeholder.classList.add('hidden');
            display.textContent = nameSigned;
            display.classList.remove('hidden');
        } else if (isMyTurn) {
            // Need to sign
            inputContainer.classList.remove('hidden');
            placeholder.classList.add('hidden');
            display.classList.add('hidden');

            // Button Handler (One time bind check needed or removeListener)
            btn.onclick = (e) => {
                e.preventDefault();
                const val = inputName.value.trim();
                if (!val) return notify("Debe escribir su nombre para firmar");
                fetchNui('signContract', { contractId: c.id, signedName: val });
            };
        } else {
            // Waiting or not my role
            inputContainer.classList.add('hidden');
            placeholder.classList.remove('hidden');
            display.classList.add('hidden');
        }
    };

    renderSigBlock('seller', ui.signatures.sellerInputContainer, ui.signatures.sellerDisplay, ui.signatures.sellerPlaceholder, ui.signatures.sellerBtn, ui.signatures.sellerInputName);
    renderSigBlock('buyer', ui.signatures.buyerInputContainer, ui.signatures.buyerDisplay, ui.signatures.buyerPlaceholder, ui.signatures.buyerBtn, ui.signatures.buyerInputName);

    // Intermediary Stamp
    if (s === 'executed') {
        ui.signatures.intermediaryStamp.classList.remove('hidden');
    } else {
        ui.signatures.intermediaryStamp.classList.add('hidden');
    }

    // --- Control Buttons (Intermediary Only) ---
    if (r === 'intermediary' || r === 'seller') {
        ui.controls.container.classList.remove('hidden');

        // Toggle specific buttons
        toggle(ui.controls.create, (r === 'seller' && s === 'draft'));
        toggle(ui.controls.execute, (r === 'intermediary' && s === 'signed'));
        toggle(ui.controls.reject, (s !== 'draft' && s !== 'executed' && s !== 'cancelled'));
    } else {
        ui.controls.container.classList.add('hidden');
    }
}

// --- UTILS ---
function getStatusClass(status) {
    switch (status) {
        case 'draft': return 'bg-gray-100 text-gray-500';
        case 'pending_signatures': return 'bg-orange-50 text-orange-600 border-orange-500';
        case 'signed': return 'bg-blue-50 text-blue-800 border-blue-800';
        case 'executed': return 'bg-green-50 text-green-800 border-green-800';
        case 'cancelled': return 'bg-red-50 text-red-800 line-through';
        default: return '';
    }
}

function toggle(el, show) {
    show ? el.classList.remove('hidden') : el.classList.add('hidden');
}

function notify(msg) {
    ui.msg.textContent = msg;
    setTimeout(() => ui.msg.textContent = '', 3000);
}

function messageHandler(e) {
    const d = e.data;
    if (d.action === 'openContract') openUI(d.role, d.contractData);
    if (d.action === 'updateContract') {
        if (!mounted) mountUI();
        updateState(d.contractData);
    }
    if (d.action === 'closeUI') closeUI();
}

function bindGlobalListeners() {
    keydownHandler = (e) => { if (e.key === 'Escape') closeUI(); };
    document.addEventListener('keydown', keydownHandler);
}

function unbindGlobalListeners() {
    if (keydownHandler) document.removeEventListener('keydown', keydownHandler);
    keydownHandler = null;
}

async function fetchNui(evt, data = {}) {
    if (!window.GetParentResourceName) return;
    await fetch(`https://${resourceName}/${evt}`, {
        method: 'POST', body: JSON.stringify(data)
    });
}

// Dev helpers removed