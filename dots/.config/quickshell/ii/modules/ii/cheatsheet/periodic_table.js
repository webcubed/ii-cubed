// List of rows
const elements = [
    [
        { name: 'Hydrogen', symbol: 'H', number: 1, weight: 1.01, type: 'nonmetal' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: 'Helium', symbol: 'He', number: 2, weight: 4.00, type: 'noblegas' },
    ],
    [
        { name: 'Lithium', symbol: 'Li', number: 3, weight: 6.94, type: 'metal' },
        { name: 'Beryllium', symbol: 'Be', number: 4, weight: 9.01, type: 'metal' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: 'Boron', symbol: 'B', number: 5, weight: 10.81, type: 'nonmetal' },
        { name: 'Carbon', symbol: 'C', number: 6, weight: 12.01, type: 'nonmetal' },
        { name: 'Nitrogen', symbol: 'N', number: 7, weight: 14.01, type: 'nonmetal' },
        { name: 'Oxygen', symbol: 'O', number: 8, weight: 16, type: 'nonmetal' },
        { name: 'Fluorine', symbol: 'F', number: 9, weight: 19, type: 'nonmetal' },
        { name: 'Neon', symbol: 'Ne', number: 10, weight: 20.18, type: 'noblegas' },


    ],
    [
        { name: 'Sodium', symbol: 'Na', number: 11, weight: 22.99, type: 'metal' },
        { name: 'Magnesium', symbol: 'Mg', number: 12, weight: 24.31, type: 'metal' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: 'Aluminum', symbol: 'Al', number: 13, weight: 26.98, type: 'metal' },
        { name: 'Silicon', symbol: 'Si', number: 14, weight: 28.09, type: 'nonmetal' },
        { name: 'Phosphorus', symbol: 'P', number: 15, weight: 30.97, type: 'nonmetal' },
        { name: 'Sulfur', symbol: 'S', number: 16, weight: 32.07, type: 'nonmetal' },
        { name: 'Chlorine', symbol: 'Cl', number: 17, weight: 35.45, type: 'nonmetal' },
        { name: 'Argon', symbol: 'Ar', number: 18, weight: 39.95, type: 'noblegas' },
    ],
    [
        { name: 'Potassium', symbol: 'K', number: 19, weight: 39.098, type: 'metal' },
        { name: 'Calcium', symbol: 'Ca', number: 20, weight: 40.078, type: 'metal' },
        { name: 'Scandium', symbol: 'Sc', number: 21, weight: 44.956, type: 'metal' },
        { name: 'Titanium', symbol: 'Ti', number: 22, weight: 47.87, type: 'metal' },
        { name: 'Vanadium', symbol: 'V', number: 23, weight: 50.94, type: 'metal' },
        { name: 'Chromium', symbol: 'Cr', number: 24, weight: 52, type: 'metal'/*, icon: 'chromium-browser'*/ },
        { name: 'Manganese', symbol: 'Mn', number: 25, weight: 54.94, type: 'metal' },
        { name: 'Iron', symbol: 'Fe', number: 26, weight: 55.85, type: 'metal' },
        { name: 'Cobalt', symbol: 'Co', number: 27, weight: 58.93, type: 'metal' },
        { name: 'Nickel', symbol: 'Ni', number: 28, weight: 58.69, type: 'metal' },
        { name: 'Copper', symbol: 'Cu', number: 29, weight: 63.55, type: 'metal' },
        { name: 'Zinc', symbol: 'Zn', number: 30, weight: 65.38, type: 'metal' },
        { name: 'Gallium', symbol: 'Ga', number: 31, weight: 69.72, type: 'metal' },
        { name: 'Germanium', symbol: 'Ge', number: 32, weight: 72.63, type: 'metal' },
        { name: 'Arsenic', symbol: 'As', number: 33, weight: 74.92, type: 'nonmetal' },
        { name: 'Selenium', symbol: 'Se', number: 34, weight: 78.96, type: 'nonmetal' },
        { name: 'Bromine', symbol: 'Br', number: 35, weight: 79.904, type: 'nonmetal' },
        { name: 'Krypton', symbol: 'Kr', number: 36, weight: 83.8, type: 'noblegas' },
    ],
    [
        { name: 'Rubidium', symbol: 'Rb', number: 37, weight: 85.47, type: 'metal' },
        { name: 'Strontium', symbol: 'Sr', number: 38, weight: 87.62, type: 'metal' },
        { name: 'Yttrium', symbol: 'Y', number: 39, weight: 88.91, type: 'metal' },
        { name: 'Zirconium', symbol: 'Zr', number: 40, weight: 91.22, type: 'metal' },
        { name: 'Niobium', symbol: 'Nb', number: 41, weight: 92.91, type: 'metal' },
        { name: 'Molybdenum', symbol: 'Mo', number: 42, weight: 95.94, type: 'metal' },
        { name: 'Technetium', symbol: 'Tc', number: 43, weight: 98, type: 'metal' },
        { name: 'Ruthenium', symbol: 'Ru', number: 44, weight: 101.07, type: 'metal' },
        { name: 'Rhodium', symbol: 'Rh', number: 45, weight: 102.91, type: 'metal' },
        { name: 'Palladium', symbol: 'Pd', number: 46, weight: 106.42, type: 'metal' },
        { name: 'Silver', symbol: 'Ag', number: 47, weight: 107.87, type: 'metal' },
        { name: 'Cadmium', symbol: 'Cd', number: 48, weight: 112.41, type: 'metal' },
        { name: 'Indium', symbol: 'In', number: 49, weight: 114.82, type: 'metal' },
        { name: 'Tin', symbol: 'Sn', number: 50, weight: 118.71, type: 'metal' },
        { name: 'Antimony', symbol: 'Sb', number: 51, weight: 121.76, type: 'metal' },
        { name: 'Tellurium', symbol: 'Te', number: 52, weight: 127.6, type: 'nonmetal' },
        { name: 'Iodine', symbol: 'I', number: 53, weight: 126.9, type: 'nonmetal' },
        { name: 'Xenon', symbol: 'Xe', number: 54, weight: 131.29, type: 'noblegas' },
    ],
    [
        { name: 'Cesium', symbol: 'Cs', number: 55, weight: 132.91, type: 'metal' },
        { name: 'Barium', symbol: 'Ba', number: 56, weight: 137.33, type: 'metal' },
        { name: 'Lanthanum', symbol: 'La', number: 57, weight: 138.91, type: 'lanthanum' },
        { name: 'Hafnium', symbol: 'Hf', number: 72, weight: 178.49, type: 'metal' },
        { name: 'Tantalum', symbol: 'Ta', number: 73, weight: 180.95, type: 'metal' },
        { name: 'Tungsten', symbol: 'W', number: 74, weight: 183.84, type: 'metal' },
        { name: 'Rhenium', symbol: 'Re', number: 75, weight: 186.21, type: 'metal' },
        { name: 'Osmium', symbol: 'Os', number: 76, weight: 190.23, type: 'metal' },
        { name: 'Iridium', symbol: 'Ir', number: 77, weight: 192.22, type: 'metal' },
        { name: 'Platinum', symbol: 'Pt', number: 78, weight: 195.09, type: 'metal' },
        { name: 'Gold', symbol: 'Au', number: 79, weight: 196.97, type: 'metal' },
        { name: 'Mercury', symbol: 'Hg', number: 80, weight: 200.59, type: 'metal' },
        { name: 'Thallium', symbol: 'Tl', number: 81, weight: 204.38, type: 'metal' },
        { name: 'Lead', symbol: 'Pb', number: 82, weight: 207.2, type: 'metal' },
        { name: 'Bismuth', symbol: 'Bi', number: 83, weight: 208.98, type: 'metal' },
        { name: 'Polonium', symbol: 'Po', number: 84, weight: 209, type: 'metal' },
        { name: 'Astatine', symbol: 'At', number: 85, weight: 210, type: 'nonmetal' },
        { name: 'Radon', symbol: 'Rn', number: 86, weight: 222, type: 'noblegas' },
    ],
    [
        { name: 'Francium', symbol: 'Fr', number: 87, weight: 223, type: 'metal' },
        { name: 'Radium', symbol: 'Ra', number: 88, weight: 226, type: 'metal' },
        { name: 'Actinium', symbol: 'Ac', number: 89, weight: 227, type: 'actinium' },
        { name: 'Rutherfordium', symbol: 'Rf', number: 104, weight: 267, type: 'metal' },
        { name: 'Dubnium', symbol: 'Db', number: 105, weight: 268, type: 'metal' },
        { name: 'Seaborgium', symbol: 'Sg', number: 106, weight: 271, type: 'metal' },
        { name: 'Bohrium', symbol: 'Bh', number: 107, weight: 272, type: 'metal' },
        { name: 'Hassium', symbol: 'Hs', number: 108, weight: 277, type: 'metal' },
        { name: 'Meitnerium', symbol: 'Mt', number: 109, weight: 278, type: 'metal' },
        { name: 'Darmstadtium', symbol: 'Ds', number: 110, weight: 281, type: 'metal' },
        { name: 'Roentgenium', symbol: 'Rg', number: 111, weight: 280, type: 'metal' },
        { name: 'Copernicium', symbol: 'Cn', number: 112, weight: 285, type: 'metal' },
        { name: 'Nihonium', symbol: 'Nh', number: 113, weight: 286, type: 'metal' },
        { name: 'Flerovium', symbol: 'Fl', number: 114, weight: 289, type: 'metal' },
        { name: 'Moscovium', symbol: 'Mc', number: 115, weight: 290, type: 'metal' },
        { name: 'Livermorium', symbol: 'Lv', number: 116, weight: 293, type: 'metal' },
        { name: 'Tennessine', symbol: 'Ts', number: 117, weight: 294, type: 'metal' },
        { name: 'Oganesson', symbol: 'Og', number: 118, weight: 294, type: 'noblegas' },
    ],
]

const series = [
    [
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: 'Cerium', symbol: 'Ce', number: 58, weight: 140.12, type: 'lanthanum' },
        { name: 'Praseodymium', symbol: 'Pr', number: 59, weight: 140.91, type: 'lanthanum' },
        { name: 'Neodymium', symbol: 'Nd', number: 60, weight: 144.24, type: 'lanthanum' },
        { name: 'Promethium', symbol: 'Pm', number: 61, weight: 145, type: 'lanthanum' },
        { name: 'Samarium', symbol: 'Sm', number: 62, weight: 150.36, type: 'lanthanum' },
        { name: 'Europium', symbol: 'Eu', number: 63, weight: 151.96, type: 'lanthanum' },
        { name: 'Gadolinium', symbol: 'Gd', number: 64, weight: 157.25, type: 'lanthanum' },
        { name: 'Terbium', symbol: 'Tb', number: 65, weight: 158.93, type: 'lanthanum' },
        { name: 'Dysprosium', symbol: 'Dy', number: 66, weight: 162.5, type: 'lanthanum' },
        { name: 'Holmium', symbol: 'Ho', number: 67, weight: 164.93, type: 'lanthanum' },
        { name: 'Erbium', symbol: 'Er', number: 68, weight: 167.26, type: 'lanthanum' },
        { name: 'Thulium', symbol: 'Tm', number: 69, weight: 168.93, type: 'lanthanum' },
        { name: 'Ytterbium', symbol: 'Yb', number: 70, weight: 173.04, type: 'lanthanum' },
        { name: 'Lutetium', symbol: 'Lu', number: 71, weight: 174.97, type: 'lanthanum' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
    ],
    [
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
        { name: 'Thorium', symbol: 'Th', number: 90, weight: 232.04, type: 'actinium' },
        { name: 'Protactinium', symbol: 'Pa', number: 91, weight: 231.04, type: 'actinium' },
        { name: 'Uranium', symbol: 'U', number: 92, weight: 238.03, type: 'actinium' },
        { name: 'Neptunium', symbol: 'Np', number: 93, weight: 237, type: 'actinium' },
        { name: 'Plutonium', symbol: 'Pu', number: 94, weight: 244, type: 'actinium' },
        { name: 'Americium', symbol: 'Am', number: 95, weight: 243, type: 'actinium' },
        { name: 'Curium', symbol: 'Cm', number: 96, weight: 247, type: 'actinium' },
        { name: 'Berkelium', symbol: 'Bk', number: 97, weight: 247, type: 'actinium' },
        { name: 'Californium', symbol: 'Cf', number: 98, weight: 251, type: 'actinium' },
        { name: 'Einsteinium', symbol: 'Es', number: 99, weight: 252, type: 'actinium' },
        { name: 'Fermium', symbol: 'Fm', number: 100, weight: 257, type: 'actinium' },
        { name: 'Mendelevium', symbol: 'Md', number: 101, weight: 258, type: 'actinium' },
        { name: 'Nobelium', symbol: 'No', number: 102, weight: 259, type: 'actinium' },
        { name: 'Lawrencium', symbol: 'Lr', number: 103, weight: 262, type: 'actinium' },
        { name: '', symbol: '', number: -1, weight: 0, type: 'empty' },
    ],
];

const niceTypes = {
    'metal': "Metal",
    'nonmetal': "Nonmetal",
    'noblegas': "Noble gas",
    'lanthanum': "Lanthanum",
    'actinium': "Actinium"
}

// ---------------------------------------------------------------------------
// Per-element reference data for the AP Chem readout.
//
// `en`  Pauling electronegativity (null where none is defined)
// `ox`  oxidation states, `common` the ones worth memorising (filled pills)
// `config` IUPAC ground-state configuration in noble-gas shorthand
// `full`   same configuration with the core written out
// ---------------------------------------------------------------------------
const details = {
    // en: Pauling electronegativity · ox/common: oxidation states · config/full:
    // electron configuration · radius: pm · ionization: first IE, kJ/mol ·
    // phase: state at STP
    1: { en: 2.20, ox: [-1, 1], common: [1], config: "1s1", full: "1s1", radius: 120, ionization: 1312, phase: "gas" },
    2: { en: null, ox: [], common: [], config: "1s2", full: "1s2", radius: 140, ionization: 2372.3, phase: "gas" },
    3: { en: 0.98, ox: [1], common: [1], config: "[He] 2s1", full: "1s2 2s1", radius: 182, ionization: 520.2, phase: "solid" },
    4: { en: 1.57, ox: [2], common: [2], config: "[He] 2s2", full: "1s2 2s2", radius: 153, ionization: 899.5, phase: "solid" },
    5: { en: 2.04, ox: [3], common: [3], config: "[He] 2s2 2p1", full: "1s2 2s2 2p1", radius: 192, ionization: 800.6, phase: "solid" },
    6: { en: 2.55, ox: [-4, -3, -2, -1, 1, 2, 3, 4], common: [-4, 4], config: "[He] 2s2 2p2", full: "1s2 2s2 2p2", radius: 170, ionization: 1086.4, phase: "solid" },
    7: { en: 3.04, ox: [-3, -2, -1, 1, 2, 3, 4, 5], common: [-3, 3, 5], config: "[He] 2s2 2p3", full: "1s2 2s2 2p3", radius: 155, ionization: 1402.3, phase: "gas" },
    8: { en: 3.44, ox: [-2, -1, 1, 2], common: [-2], config: "[He] 2s2 2p4", full: "1s2 2s2 2p4", radius: 152, ionization: 1313.9, phase: "gas" },
    9: { en: 3.98, ox: [-1], common: [-1], config: "[He] 2s2 2p5", full: "1s2 2s2 2p5", radius: 135, ionization: 1681.1, phase: "gas" },
    10: { en: null, ox: [], common: [], config: "[He] 2s2 2p6", full: "1s2 2s2 2p6", radius: 154, ionization: 2080.7, phase: "gas" },
    11: { en: 0.93, ox: [1], common: [1], config: "[Ne] 3s1", full: "1s2 2s2 2p6 3s1", radius: 227, ionization: 495.8, phase: "solid" },
    12: { en: 1.31, ox: [2], common: [2], config: "[Ne] 3s2", full: "1s2 2s2 2p6 3s2", radius: 173, ionization: 737.7, phase: "solid" },
    13: { en: 1.61, ox: [3], common: [3], config: "[Ne] 3s2 3p1", full: "1s2 2s2 2p6 3s2 3p1", radius: 184, ionization: 577.6, phase: "solid" },
    14: { en: 1.90, ox: [-4, 4], common: [-4, 4], config: "[Ne] 3s2 3p2", full: "1s2 2s2 2p6 3s2 3p2", radius: 210, ionization: 786.5, phase: "solid" },
    15: { en: 2.19, ox: [-3, 3, 5], common: [-3, 3, 5], config: "[Ne] 3s2 3p3", full: "1s2 2s2 2p6 3s2 3p3", radius: 180, ionization: 1011.8, phase: "solid" },
    16: { en: 2.58, ox: [-2, 2, 4, 6], common: [-2, 4, 6], config: "[Ne] 3s2 3p4", full: "1s2 2s2 2p6 3s2 3p4", radius: 180, ionization: 999.6, phase: "solid" },
    17: { en: 3.16, ox: [-1, 1, 3, 5, 7], common: [-1, 1, 5, 7], config: "[Ne] 3s2 3p5", full: "1s2 2s2 2p6 3s2 3p5", radius: 175, ionization: 1251.2, phase: "gas" },
    18: { en: null, ox: [], common: [], config: "[Ne] 3s2 3p6", full: "1s2 2s2 2p6 3s2 3p6", radius: 188, ionization: 1520.6, phase: "gas" },
    19: { en: 0.82, ox: [1], common: [1], config: "[Ar] 4s1", full: "1s2 2s2 2p6 3s2 3p6 4s1", radius: 275, ionization: 418.8, phase: "solid" },
    20: { en: 1.00, ox: [2], common: [2], config: "[Ar] 4s2", full: "1s2 2s2 2p6 3s2 3p6 4s2", radius: 231, ionization: 589.8, phase: "solid" },
    21: { en: 1.36, ox: [3], common: [3], config: "[Ar] 3d1 4s2", full: "1s2 2s2 2p6 3s2 3p6 3d1 4s2", radius: 211, ionization: 633, phase: "solid" },
    22: { en: 1.54, ox: [2, 3, 4], common: [4], config: "[Ar] 3d2 4s2", full: "1s2 2s2 2p6 3s2 3p6 3d2 4s2", radius: 187, ionization: 658.8, phase: "solid" },
    23: { en: 1.63, ox: [2, 3, 4, 5], common: [4, 5], config: "[Ar] 3d3 4s2", full: "1s2 2s2 2p6 3s2 3p6 3d3 4s2", radius: 179, ionization: 650.9, phase: "solid" },
    24: { en: 1.66, ox: [2, 3, 6], common: [3, 6], config: "[Ar] 3d5 4s1", full: "1s2 2s2 2p6 3s2 3p6 3d5 4s1", radius: 189, ionization: 652.9, phase: "solid" },
    25: { en: 1.55, ox: [2, 3, 4, 6, 7], common: [2, 4, 7], config: "[Ar] 3d5 4s2", full: "1s2 2s2 2p6 3s2 3p6 3d5 4s2", radius: 197, ionization: 717.3, phase: "solid" },
    26: { en: 1.83, ox: [2, 3, 6], common: [2, 3], config: "[Ar] 3d6 4s2", full: "1s2 2s2 2p6 3s2 3p6 3d6 4s2", radius: 194, ionization: 762.4, phase: "solid" },
    27: { en: 1.88, ox: [2, 3], common: [2, 3], config: "[Ar] 3d7 4s2", full: "1s2 2s2 2p6 3s2 3p6 3d7 4s2", radius: 192, ionization: 760.4, phase: "solid" },
    28: { en: 1.91, ox: [2, 3], common: [2], config: "[Ar] 3d8 4s2", full: "1s2 2s2 2p6 3s2 3p6 3d8 4s2", radius: 163, ionization: 737.1, phase: "solid" },
    29: { en: 1.90, ox: [1, 2], common: [1, 2], config: "[Ar] 3d10 4s1", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s1", radius: 140, ionization: 745.4, phase: "solid" },
    30: { en: 1.65, ox: [2], common: [2], config: "[Ar] 3d10 4s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2", radius: 139, ionization: 906.4, phase: "solid" },
    31: { en: 1.81, ox: [3], common: [3], config: "[Ar] 3d10 4s2 4p1", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p1", radius: 187, ionization: 578.8, phase: "solid" },
    32: { en: 2.01, ox: [2, 4], common: [4], config: "[Ar] 3d10 4s2 4p2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p2", radius: 211, ionization: 762.2, phase: "solid" },
    33: { en: 2.18, ox: [-3, 3, 5], common: [3, 5], config: "[Ar] 3d10 4s2 4p3", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p3", radius: 185, ionization: 947, phase: "solid" },
    34: { en: 2.55, ox: [-2, 4, 6], common: [-2, 4], config: "[Ar] 3d10 4s2 4p4", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p4", radius: 190, ionization: 940.9, phase: "solid" },
    35: { en: 2.96, ox: [-1, 1, 3, 5, 7], common: [-1], config: "[Ar] 3d10 4s2 4p5", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p5", radius: 183, ionization: 1139.9, phase: "liquid" },
    36: { en: 3.00, ox: [2], common: [], config: "[Ar] 3d10 4s2 4p6", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6", radius: 202, ionization: 1350.8, phase: "gas" },
    37: { en: 0.82, ox: [1], common: [1], config: "[Kr] 5s1", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 5s1", radius: 303, ionization: 403, phase: "solid" },
    38: { en: 0.95, ox: [2], common: [2], config: "[Kr] 5s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 5s2", radius: 249, ionization: 549.5, phase: "solid" },
    39: { en: 1.22, ox: [3], common: [3], config: "[Kr] 4d1 5s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d1 5s2", radius: 219, ionization: 599.8, phase: "solid" },
    40: { en: 1.33, ox: [4], common: [4], config: "[Kr] 4d2 5s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d2 5s2", radius: 186, ionization: 640.1, phase: "solid" },
    41: { en: 1.60, ox: [3, 5], common: [5], config: "[Kr] 4d4 5s1", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d4 5s1", radius: 207, ionization: 652.1, phase: "solid" },
    42: { en: 2.16, ox: [2, 3, 4, 5, 6], common: [6], config: "[Kr] 4d5 5s1", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d5 5s1", radius: 209, ionization: 684.3, phase: "solid" },
    43: { en: 1.90, ox: [4, 6, 7], common: [7], config: "[Kr] 4d5 5s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d5 5s2", radius: 209, ionization: 702.4, phase: "solid" },
    44: { en: 2.20, ox: [2, 3, 4, 6, 8], common: [3, 4], config: "[Kr] 4d7 5s1", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d7 5s1", radius: 207, ionization: 710.2, phase: "solid" },
    45: { en: 2.28, ox: [1, 2, 3, 4], common: [3], config: "[Kr] 4d8 5s1", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d8 5s1", radius: 195, ionization: 719.7, phase: "solid" },
    46: { en: 2.20, ox: [2, 4], common: [2], config: "[Kr] 4d10", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10", radius: 202, ionization: 804.4, phase: "solid" },
    47: { en: 1.93, ox: [1, 2, 3], common: [1], config: "[Kr] 4d10 5s1", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 5s1", radius: 172, ionization: 731, phase: "solid" },
    48: { en: 1.69, ox: [2], common: [2], config: "[Kr] 4d10 5s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 5s2", radius: 158, ionization: 867.8, phase: "solid" },
    49: { en: 1.78, ox: [1, 3], common: [3], config: "[Kr] 4d10 5s2 5p1", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 5s2 5p1", radius: 193, ionization: 558.3, phase: "solid" },
    50: { en: 1.96, ox: [2, 4], common: [2, 4], config: "[Kr] 4d10 5s2 5p2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 5s2 5p2", radius: 217, ionization: 708.6, phase: "solid" },
    51: { en: 2.05, ox: [-3, 3, 5], common: [3, 5], config: "[Kr] 4d10 5s2 5p3", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 5s2 5p3", radius: 206, ionization: 833.6, phase: "solid" },
    52: { en: 2.10, ox: [-2, 4, 6], common: [-2, 4], config: "[Kr] 4d10 5s2 5p4", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 5s2 5p4", radius: 206, ionization: 869.3, phase: "solid" },
    53: { en: 2.66, ox: [-1, 1, 3, 5, 7], common: [-1, 5, 7], config: "[Kr] 4d10 5s2 5p5", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 5s2 5p5", radius: 198, ionization: 1008.4, phase: "solid" },
    54: { en: 2.60, ox: [2, 4, 6, 8], common: [], config: "[Kr] 4d10 5s2 5p6", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 5s2 5p6", radius: 216, ionization: 1170.4, phase: "gas" },
    55: { en: 0.79, ox: [1], common: [1], config: "[Xe] 6s1", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 5s2 5p6 6s1", radius: 343, ionization: 375.7, phase: "solid" },
    56: { en: 0.89, ox: [2], common: [2], config: "[Xe] 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 5s2 5p6 6s2", radius: 268, ionization: 502.9, phase: "solid" },
    57: { en: 1.10, ox: [3], common: [3], config: "[Xe] 5d1 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 5s2 5p6 5d1 6s2", radius: 240, ionization: 538.1, phase: "solid" },
    58: { en: 1.12, ox: [3, 4], common: [3, 4], config: "[Xe] 4f1 5d1 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f1 5s2 5p6 5d1 6s2", radius: 235, ionization: 534.4, phase: "solid" },
    59: { en: 1.13, ox: [3, 4], common: [3], config: "[Xe] 4f3 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f3 5s2 5p6 6s2", radius: 239, ionization: 527.2, phase: "solid" },
    60: { en: 1.14, ox: [3], common: [3], config: "[Xe] 4f4 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f4 5s2 5p6 6s2", radius: 229, ionization: 533.1, phase: "solid" },
    61: { en: 1.13, ox: [3], common: [3], config: "[Xe] 4f5 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f5 5s2 5p6 6s2", radius: 236, ionization: 535.5, phase: "solid" },
    62: { en: 1.17, ox: [2, 3], common: [3], config: "[Xe] 4f6 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f6 5s2 5p6 6s2", radius: 229, ionization: 544.6, phase: "solid" },
    63: { en: 1.20, ox: [2, 3], common: [2, 3], config: "[Xe] 4f7 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f7 5s2 5p6 6s2", radius: 233, ionization: 547.1, phase: "solid" },
    64: { en: 1.20, ox: [3], common: [3], config: "[Xe] 4f7 5d1 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f7 5s2 5p6 5d1 6s2", radius: 237, ionization: 593.4, phase: "solid" },
    65: { en: 1.10, ox: [3, 4], common: [3], config: "[Xe] 4f9 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f9 5s2 5p6 6s2", radius: 221, ionization: 565.8, phase: "solid" },
    66: { en: 1.22, ox: [3], common: [3], config: "[Xe] 4f10 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f10 5s2 5p6 6s2", radius: 229, ionization: 573, phase: "solid" },
    67: { en: 1.23, ox: [3], common: [3], config: "[Xe] 4f11 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f11 5s2 5p6 6s2", radius: 216, ionization: 581, phase: "solid" },
    68: { en: 1.24, ox: [3], common: [3], config: "[Xe] 4f12 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f12 5s2 5p6 6s2", radius: 235, ionization: 589.3, phase: "solid" },
    69: { en: 1.25, ox: [3], common: [3], config: "[Xe] 4f13 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f13 5s2 5p6 6s2", radius: 227, ionization: 596.7, phase: "solid" },
    70: { en: 1.10, ox: [2, 3], common: [3], config: "[Xe] 4f14 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 6s2", radius: 242, ionization: 603.4, phase: "solid" },
    71: { en: 1.27, ox: [3], common: [3], config: "[Xe] 4f14 5d1 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d1 6s2", radius: 221, ionization: 523.5, phase: "solid" },
    72: { en: 1.30, ox: [4], common: [4], config: "[Xe] 4f14 5d2 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d2 6s2", radius: 212, ionization: 658.5, phase: "solid" },
    73: { en: 1.50, ox: [5], common: [5], config: "[Xe] 4f14 5d3 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d3 6s2", radius: 217, ionization: 761.3, phase: "solid" },
    74: { en: 2.36, ox: [2, 3, 4, 5, 6], common: [6], config: "[Xe] 4f14 5d4 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d4 6s2", radius: 210, ionization: 770, phase: "solid" },
    75: { en: 1.90, ox: [4, 6, 7], common: [7], config: "[Xe] 4f14 5d5 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d5 6s2", radius: 217, ionization: 760.3, phase: "solid" },
    76: { en: 2.20, ox: [2, 3, 4, 6, 8], common: [4, 8], config: "[Xe] 4f14 5d6 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d6 6s2", radius: 216, ionization: 839.4, phase: "solid" },
    77: { en: 2.20, ox: [3, 4, 6], common: [3, 4], config: "[Xe] 4f14 5d7 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d7 6s2", radius: 202, ionization: 878, phase: "solid" },
    78: { en: 2.28, ox: [2, 4], common: [2, 4], config: "[Xe] 4f14 5d9 6s1", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d9 6s1", radius: 209, ionization: 868.4, phase: "solid" },
    79: { en: 2.54, ox: [1, 3], common: [3], config: "[Xe] 4f14 5d10 6s1", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 6s1", radius: 166, ionization: 890.2, phase: "solid" },
    80: { en: 2.00, ox: [1, 2], common: [2], config: "[Xe] 4f14 5d10 6s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 6s2", radius: 209, ionization: 1007.1, phase: "liquid" },
    81: { en: 1.62, ox: [1, 3], common: [1], config: "[Xe] 4f14 5d10 6s2 6p1", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 6s2 6p1", radius: 196, ionization: 589.3, phase: "solid" },
    82: { en: 2.33, ox: [2, 4], common: [2], config: "[Xe] 4f14 5d10 6s2 6p2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 6s2 6p2", radius: 202, ionization: 715.6, phase: "solid" },
    83: { en: 2.02, ox: [3, 5], common: [3], config: "[Xe] 4f14 5d10 6s2 6p3", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 6s2 6p3", radius: 207, ionization: 703.3, phase: "solid" },
    84: { en: 2.00, ox: [-2, 2, 4, 6], common: [4], config: "[Xe] 4f14 5d10 6s2 6p4", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 6s2 6p4", radius: 197, ionization: 812.1, phase: "solid" },
    85: { en: 2.20, ox: [-1, 1], common: [-1], config: "[Xe] 4f14 5d10 6s2 6p5", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 6s2 6p5", radius: 202, ionization: 916.6, phase: "solid" },
    86: { en: 2.20, ox: [2], common: [], config: "[Xe] 4f14 5d10 6s2 6p6", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 6s2 6p6", radius: 220, ionization: 1036.7, phase: "gas" },
    87: { en: 0.70, ox: [1], common: [1], config: "[Rn] 7s1", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 6s2 6p6 7s1", radius: 348, ionization: 376.3, phase: "solid" },
    88: { en: 0.90, ox: [2], common: [2], config: "[Rn] 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 6s2 6p6 7s2", radius: 283, ionization: 509.3, phase: "solid" },
    89: { en: 1.10, ox: [3], common: [3], config: "[Rn] 6d1 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 6s2 6p6 6d1 7s2", radius: 260, ionization: 498.8, phase: "solid" },
    90: { en: 1.30, ox: [4], common: [4], config: "[Rn] 6d2 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 6s2 6p6 6d2 7s2", radius: 237, ionization: 586.6, phase: "solid" },
    91: { en: 1.50, ox: [4, 5], common: [5], config: "[Rn] 5f2 6d1 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f2 6s2 6p6 6d1 7s2", radius: 243, ionization: 568.3, phase: "solid" },
    92: { en: 1.38, ox: [3, 4, 5, 6], common: [4, 6], config: "[Rn] 5f3 6d1 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f3 6s2 6p6 6d1 7s2", radius: 240, ionization: 597.6, phase: "solid" },
    93: { en: 1.36, ox: [3, 4, 5, 6, 7], common: [5], config: "[Rn] 5f4 6d1 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f4 6s2 6p6 6d1 7s2", radius: 221, ionization: 604.6, phase: "solid" },
    94: { en: 1.28, ox: [3, 4, 5, 6], common: [4], config: "[Rn] 5f6 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f6 6s2 6p6 7s2", radius: 243, ionization: 584.7, phase: "solid" },
    95: { en: 1.13, ox: [3, 4, 5, 6], common: [3], config: "[Rn] 5f7 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f7 6s2 6p6 7s2", radius: 244, ionization: 578.2, phase: "solid" },
    96: { en: 1.28, ox: [3, 4], common: [3], config: "[Rn] 5f7 6d1 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f7 6s2 6p6 6d1 7s2", radius: 245, ionization: 580.8, phase: "solid" },
    97: { en: 1.30, ox: [3, 4], common: [3], config: "[Rn] 5f9 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f9 6s2 6p6 7s2", radius: 244, ionization: 601.1, phase: "solid" },
    98: { en: 1.30, ox: [3], common: [3], config: "[Rn] 5f10 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f10 6s2 6p6 7s2", radius: 245, ionization: 607.9, phase: "solid" },
    99: { en: 1.30, ox: [3], common: [3], config: "[Rn] 5f11 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f11 6s2 6p6 7s2", radius: 245, ionization: 619.4, phase: "solid" },
    100: { en: 1.30, ox: [3], common: [3], config: "[Rn] 5f12 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f12 6s2 6p6 7s2", radius: null, ionization: 627.2, phase: "solid" },
    101: { en: 1.30, ox: [2, 3], common: [3], config: "[Rn] 5f13 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f13 6s2 6p6 7s2", radius: null, ionization: 634.9, phase: "solid" },
    102: { en: 1.30, ox: [2, 3], common: [2], config: "[Rn] 5f14 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 7s2", radius: null, ionization: 641.6, phase: "solid" },
    103: { en: 1.30, ox: [3], common: [3], config: "[Rn] 5f14 7s2 7p1", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 7s2 7p1", radius: null, ionization: null, phase: "solid" },
    104: { en: null, ox: [4], common: [4], config: "[Rn] 5f14 6d2 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 6d2 7s2", radius: null, ionization: null, phase: "solid" },
    105: { en: null, ox: [5], common: [5], config: "[Rn] 5f14 6d3 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 6d3 7s2", radius: null, ionization: null, phase: "solid" },
    106: { en: null, ox: [6], common: [6], config: "[Rn] 5f14 6d4 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 6d4 7s2", radius: null, ionization: null, phase: "solid" },
    107: { en: null, ox: [7], common: [7], config: "[Rn] 5f14 6d5 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 6d5 7s2", radius: null, ionization: null, phase: "solid" },
    108: { en: null, ox: [8], common: [8], config: "[Rn] 5f14 6d6 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 6d6 7s2", radius: null, ionization: null, phase: "solid" },
    109: { en: null, ox: [3], common: [3], config: "[Rn] 5f14 6d7 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 6d7 7s2", radius: null, ionization: null, phase: "solid" },
    110: { en: null, ox: [4], common: [4], config: "[Rn] 5f14 6d8 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 6d8 7s2", radius: null, ionization: null, phase: "solid" },
    111: { en: null, ox: [3], common: [3], config: "[Rn] 5f14 6d9 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 6d9 7s2", radius: null, ionization: null, phase: "solid" },
    112: { en: null, ox: [2], common: [2], config: "[Rn] 5f14 6d10 7s2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 6d10 7s2", radius: null, ionization: null, phase: "solid" },
    113: { en: null, ox: [1], common: [1], config: "[Rn] 5f14 6d10 7s2 7p1", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 6d10 7s2 7p1", radius: null, ionization: null, phase: "solid" },
    114: { en: null, ox: [2], common: [2], config: "[Rn] 5f14 6d10 7s2 7p2", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 6d10 7s2 7p2", radius: null, ionization: null, phase: "solid" },
    115: { en: null, ox: [1], common: [1], config: "[Rn] 5f14 6d10 7s2 7p3", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 6d10 7s2 7p3", radius: null, ionization: null, phase: "solid" },
    116: { en: null, ox: [2], common: [2], config: "[Rn] 5f14 6d10 7s2 7p4", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 6d10 7s2 7p4", radius: null, ionization: null, phase: "solid" },
    117: { en: null, ox: [-1, 1], common: [-1], config: "[Rn] 5f14 6d10 7s2 7p5", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 6d10 7s2 7p5", radius: null, ionization: null, phase: "solid" },
    118: { en: null, ox: [], common: [], config: "[Rn] 5f14 6d10 7s2 7p6", full: "1s2 2s2 2p6 3s2 3p6 3d10 4s2 4p6 4d10 4f14 5s2 5p6 5d10 5f14 6s2 6p6 6d10 7s2 7p6", radius: null, ionization: null, phase: "gas" },
};

const detailDefaults = { en: null, ox: [], common: [], config: "", full: "" };

function detailFor(number) {
    return Object.assign({}, detailDefaults, details[number] || {});
}

const SUPERSCRIPT_DIGITS = ["⁰", "¹", "²", "³", "⁴", "⁵", "⁶", "⁷", "⁸", "⁹"];

/// "… 3d6 4s2" -> "… 3d⁶ 4s²", so configurations read like they do on paper.
function superscript(text) {
    return String(text || "").replace(/([spdf])(\d+)/g, (match, orbital, digits) =>
        orbital + digits.split("").map(digit => SUPERSCRIPT_DIGITS[Number(digit)]).join(""));
}

/// Oxidation state with an explicit sign and a real minus sign.
function oxidationLabel(value) {
    if (value === 0)
        return "0";
    return value > 0 ? "+" + value : "−" + Math.abs(value);
}

// ---------------------------------------------------------------------------
// Chemical formulas
//
// `atomicMass` is the standard atomic weight, which is what a molar mass has
// to add up; the grid's `weight` above is rounded to two decimals for the tile
// label and loses a gram's worth of precision on a big molecule. Elements
// without a stable isotope use the mass number of their longest-lived one, as
// a printed periodic table does.
// ---------------------------------------------------------------------------
const atomicMass = {
    1: 1.008, 2: 4.0026, 3: 6.94, 4: 9.0122, 5: 10.81, 6: 12.011, 7: 14.007,
    8: 15.999, 9: 18.998, 10: 20.180, 11: 22.990, 12: 24.305, 13: 26.982,
    14: 28.085, 15: 30.974, 16: 32.06, 17: 35.45, 18: 39.948, 19: 39.098,
    20: 40.078, 21: 44.956, 22: 47.867, 23: 50.942, 24: 51.996, 25: 54.938,
    26: 55.845, 27: 58.933, 28: 58.693, 29: 63.546, 30: 65.38, 31: 69.723,
    32: 72.630, 33: 74.922, 34: 78.971, 35: 79.904, 36: 83.798, 37: 85.468,
    38: 87.62, 39: 88.906, 40: 91.224, 41: 92.906, 42: 95.95, 43: 98,
    44: 101.07, 45: 102.91, 46: 106.42, 47: 107.87, 48: 112.41, 49: 114.82,
    50: 118.71, 51: 121.76, 52: 127.60, 53: 126.90, 54: 131.29, 55: 132.91,
    56: 137.33, 57: 138.91, 58: 140.12, 59: 140.91, 60: 144.24, 61: 145,
    62: 150.36, 63: 151.96, 64: 157.25, 65: 158.93, 66: 162.50, 67: 164.93,
    68: 167.26, 69: 168.93, 70: 173.05, 71: 174.97, 72: 178.49, 73: 180.95,
    74: 183.84, 75: 186.21, 76: 190.23, 77: 192.22, 78: 195.08, 79: 196.97,
    80: 200.59, 81: 204.38, 82: 207.2, 83: 208.98, 84: 209, 85: 210, 86: 222,
    87: 223, 88: 226, 89: 227, 90: 232.04, 91: 231.04, 92: 238.03, 93: 237,
    94: 244, 95: 243, 96: 247, 97: 247, 98: 251, 99: 252, 100: 257, 101: 258,
    102: 259, 103: 262, 104: 267, 105: 268, 106: 269, 107: 270, 108: 269,
    109: 278, 110: 281, 111: 282, 112: 285, 113: 286, 114: 289, 115: 290,
    116: 293, 117: 294, 118: 294
};

const SUBSCRIPT_DIGITS = ["₀", "₁", "₂", "₃", "₄", "₅", "₆", "₇", "₈", "₉"];

/// 12 -> "₁₂", so a parsed formula reads back the way it was typed.
function subscript(value) {
    return String(value).split("").map(digit => SUBSCRIPT_DIGITS[Number(digit)] ?? digit).join("");
}

/// Look a symbol up on the grid (the lanthanides and actinides live in `series`).
function elementBySymbol(symbol) {
    const wanted = String(symbol || "").toLowerCase();
    if (wanted.length === 0)
        return null;
    for (const grid of [elements, series]) {
        for (const row of grid) {
            for (const cell of row) {
                if (cell.type !== "empty" && cell.symbol.toLowerCase() === wanted)
                    return cell;
            }
        }
    }
    return null;
}

/**
 * Read a formula the way it is written on paper: element symbols with counts
 * and nested brackets — "H2O", "Ca(OH)2", "K4[Fe(CN)6]" — in any mix of case
 * ("h2o2", "NaCl"). Returns null the moment the text stops being a whole
 * formula, so a half-typed query never shows a made-up mass.
 *
 * `hasCount`, `hasGroup` and `hasCapital` let the page tell a deliberate
 * formula from a word that happens to spell element symbols: "water" reads as
 * W-At-Er, but it is typed entirely in lower case, so the page keeps searching
 * names instead.
 */
function parseFormula(text) {
    const source = String(text || "").replace(/\s+/g, "");
    if (source.length === 0 || (source[0] >= "0" && source[0] <= "9"))
        return null;

    const longest = readFormula(source, false);
    const shortest = readFormula(source, true);
    // "co2" is the one real ambiguity of case-blind typing: Co₂, or C + O₂.
    // A single symbol repeated loses to a reading that finds several elements —
    // nobody types a molecule of cobalt — while "co2o3" stays Co₂O₃ because
    // that reading already has more than one element.
    const repeated = longest && Object.keys(longest.counts).length === 1
        && longest.counts[Object.keys(longest.counts)[0]] > 1;
    const chosen = !longest ? shortest
        : (!shortest ? longest : (repeated && Object.keys(shortest.counts).length > 1 ? shortest : longest));
    if (!chosen)
        return null;

    const atoms = [];
    let mass = 0;
    let atomCount = 0;
    for (const symbol in chosen.counts) {
        const element = elementBySymbol(symbol);
        const count = chosen.counts[symbol];
        const atomMass = atomicMass[element.number] ?? element.weight;
        const total = atomMass * count;
        mass += total;
        atomCount += count;
        atoms.push({
            "number": element.number,
            "symbol": element.symbol,
            "type": element.type,
            "count": count,
            "mass": atomMass,
            "total": total
        });
    }

    return {
        "label": formulaLabel(source, chosen === shortest),
        "atoms": atoms,
        "mass": mass,
        "atomCount": atomCount,
        "elementCount": atoms.length,
        "hasCount": chosen.hasCount,
        "hasGroup": chosen.hasGroup,
        "hasCapital": /[A-Z]/.test(source)
    };
}

/// Re-capitalise and subscript the text that was typed, keeping its brackets:
/// "ca(oh)2" reads back as "Ca(OH)₂".
function formulaLabel(source, shortSymbols) {
    let label = "";
    let index = 0;
    while (index < source.length) {
        const character = source[index];
        if (character >= "0" && character <= "9") {
            const start = index;
            while (index < source.length && source[index] >= "0" && source[index] <= "9")
                index += 1;
            label += subscript(source.slice(start, index));
            continue;
        }
        if (/[A-Za-z]/.test(character)) {
            let symbol = character.toUpperCase();
            const next = source[index + 1];
            if (!shortSymbols && next && next >= "a" && next <= "z" && elementBySymbol(symbol + next)) {
                symbol += next;
                index += 2;
            } else {
                index += 1;
            }
            label += symbol;
            continue;
        }
        label += character;
        index += 1;
    }
    return label;
}

/// One pass over the text, matching the longest symbol it can (or the shortest
/// when `shortSymbols` is set, which is what resolves "co2" as C + O₂).
function readFormula(source, shortSymbols) {
    const groups = [{ counts: {}, open: "" }];
    let index = 0;
    let hasCount = false;
    let hasGroup = false;

    const readCount = () => {
        const start = index;
        while (index < source.length && source[index] >= "0" && source[index] <= "9")
            index += 1;
        if (start === index)
            return 1;
        hasCount = true;
        const value = parseInt(source.slice(start, index), 10);
        return value > 0 ? value : -1;
    };

    while (index < source.length) {
        const character = source[index];
        if (character === "(" || character === "[") {
            hasGroup = true;
            groups.push({ counts: {}, open: character });
            index += 1;
            continue;
        }
        if (character === ")" || character === "]") {
            // The bracket has to close the one that opened it, and there has
            // to be one to close at all.
            if (groups.length === 1 || (groups[groups.length - 1].open === "(") !== (character === ")"))
                return null;
            const group = groups.pop();
            index += 1;
            const multiplier = readCount();
            if (multiplier < 0)
                return null;
            const parent = groups[groups.length - 1].counts;
            for (const symbol in group.counts)
                parent[symbol] = (parent[symbol] || 0) + group.counts[symbol] * multiplier;
            continue;
        }
        let symbol = character.toUpperCase();
        if (symbol < "A" || symbol > "Z")
            return null;
        // A lower-case letter belongs to the symbol only when the pair is one
        // ("Co", not "C" + "o"), so "hcl" still reads as H + Cl.
        let length = 1;
        const next = source[index + 1];
        if (!shortSymbols && next && next >= "a" && next <= "z" && elementBySymbol(symbol + next)) {
            symbol += next;
            length = 2;
        }
        if (!elementBySymbol(symbol))
            return null;
        index += length;
        const count = readCount();
        if (count < 0)
            return null;
        const counts = groups[groups.length - 1].counts;
        counts[symbol] = (counts[symbol] || 0) + count;
    }

    if (groups.length !== 1) // a bracket was left open
        return null;
    if (Object.keys(groups[0].counts).length === 0)
        return null;

    return { "counts": groups[0].counts, "hasCount": hasCount, "hasGroup": hasGroup };
}
