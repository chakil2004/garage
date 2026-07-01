import express from 'express';
import cors from 'cors';
import admin from 'firebase-admin';
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const app = express();
const PORT = 5000;

// Middlewares
app.use(cors());
app.use(express.json());

// Initialiser Firebase Admin
const serviceAccountPath = path.join(__dirname, './serviceAccountKey.json');
let db = null;
let useFirebase = false;

if (fs.existsSync(serviceAccountPath)) {
  try {
    admin.initializeApp({
      credential: admin.credential.cert(serviceAccountPath),
    });
    db = admin.firestore();
    useFirebase = true;
    console.log('✓ Firebase Firestore initialisé');
  } catch (err) {
    console.log('⚠️  Firebase non disponible, utilisation du fichier JSON');
  }
} else {
  console.log('⚠️  serviceAccountKey.json non trouvé, utilisation du fichier JSON');
}

// Charger les données du seedData.json (pour fallback)
const seedDataPath = path.join(__dirname, '../../seedData.json');
let seedData = {};

try {
  const data = fs.readFileSync(seedDataPath, 'utf8');
  seedData = JSON.parse(data);
  console.log('✓ Données JSON chargées');
} catch (err) {
  console.error('✗ Erreur: seedData.json non trouvé');
}

// Route: Récupérer toutes les voitures
app.get('/api/voitures', async (req, res) => {
  try {
    let voitures;
    
    if (useFirebase) {
      const snapshot = await db.collection('voitures').get();
      voitures = snapshot.docs.map(doc => ({ _id: doc.id, ...doc.data() }));
    } else {
      voitures = seedData.voitures || [];
    }
    
    res.json(voitures);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// Route: Récupérer une voiture par ID
app.get('/api/voitures/:id', async (req, res) => {
  try {
    let voiture;
    
    if (useFirebase) {
      const doc = await db.collection('voitures').doc(req.params.id).get();
      if (!doc.exists) {
        return res.status(404).json({ error: 'Voiture non trouvée' });
      }
      voiture = { _id: doc.id, ...doc.data() };
    } else {
      voiture = seedData.voitures.find(v => v._id === req.params.id);
      if (!voiture) {
        return res.status(404).json({ error: 'Voiture non trouvée' });
      }
    }
    
    res.json(voiture);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// Route: Récupérer tous les propriétaires
app.get('/api/proprietaires', async (req, res) => {
  try {
    let proprietaires;
    
    if (useFirebase) {
      const snapshot = await db.collection('proprietaires').get();
      proprietaires = snapshot.docs.map(doc => ({ _id: doc.id, ...doc.data() }));
    } else {
      proprietaires = seedData.proprietaires || [];
    }
    
    res.json(proprietaires);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// Route: Récupérer toutes les réparations
app.get('/api/reparations', async (req, res) => {
  try {
    let reparations;
    
    if (useFirebase) {
      const snapshot = await db.collection('reparations').get();
      reparations = snapshot.docs.map(doc => ({ _id: doc.id, ...doc.data() }));
    } else {
      reparations = seedData.reparations || [];
    }
    
    res.json(reparations);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// Route: Récupérer les réparations d'une voiture
app.get('/api/reparations/voiture/:voitureId', async (req, res) => {
  try {
    let reparations;
    
    if (useFirebase) {
      const snapshot = await db.collection('reparations')
        .where('voiture._id', '==', req.params.voitureId)
        .get();
      reparations = snapshot.docs.map(doc => ({ _id: doc.id, ...doc.data() }));
    } else {
      reparations = seedData.reparations.filter(
        r => r.voiture._id === req.params.voitureId
      );
    }
    
    res.json(reparations);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// Route: Récupérer tous les types de voiture
app.get('/api/types-voiture', async (req, res) => {
  try {
    let types;
    
    if (useFirebase) {
      const snapshot = await db.collection('typesVoiture').get();
      types = snapshot.docs.map(doc => ({ _id: doc.id, ...doc.data() }));
    } else {
      types = seedData.typesVoiture || [];
    }
    
    res.json(types);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// Route: Récupérer toutes les pièces réparables
app.get('/api/pieces', async (req, res) => {
  try {
    let pieces;
    
    if (useFirebase) {
      const snapshot = await db.collection('piecesReparables').get();
      pieces = snapshot.docs.map(doc => ({ _id: doc.id, ...doc.data() }));
    } else {
      pieces = seedData.piecesReparables || [];
    }
    
    res.json(pieces);
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// Route: Health check
app.get('/api/health', (req, res) => {
  res.json({ 
    status: 'OK',
    message: 'Serveur fonctionne correctement',
    firebaseConnected: useFirebase,
    dataAvailable: {
      voitures: seedData.voitures ? seedData.voitures.length : 0,
      proprietaires: seedData.proprietaires ? seedData.proprietaires.length : 0,
      reparations: seedData.reparations ? seedData.reparations.length : 0,
      pieces: seedData.piecesReparables ? seedData.piecesReparables.length : 0
    }
  });
});

// Gestion des erreurs 404
app.use((req, res) => {
  res.status(404).json({ error: 'Route non trouvée' });
});

// Démarrer le serveur
app.listen(PORT, () => {
  console.log(`\n🚀 Serveur démarré sur http://localhost:${PORT}`);
  console.log(`📊 API disponible sur http://localhost:${PORT}/api`);
  console.log(`🔥 Firebase: ${useFirebase ? '✅ Connecté' : '❌ Non disponible'}\n`);
});

// Gestion des erreurs non capturées
process.on('unhandledRejection', (err) => {
  console.error('Erreur non gérée:', err);
});
