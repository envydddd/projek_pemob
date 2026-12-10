require('dotenv').config();
const express = require('express');
const cors = require('cors');

const app = express();
app.use(cors());
app.use(express.json());

const SERVER_KEY = process.env.MIDTRANS_SERVER_KEY;
const SNAP_URL = 'https://app.sandbox.midtrans.com/snap/v1/transactions';

console.log(
  'Server key terbaca:',
  SERVER_KEY ? `${SERVER_KEY.slice(0, 14)}... (panjang ${SERVER_KEY.length})` : 'KOSONG'
);

app.post('/create-transaction', async (req, res) => {
  try {
    const { orderId, amount, nama, email, phone, namaMeja, jam } = req.body;

    const payload = {
      transaction_details: { order_id: orderId, gross_amount: amount },
      customer_details: { first_name: nama, email, phone },
      item_details: [
        {
          id: namaMeja,
          price: amount,
          quantity: 1,
          name: `${namaMeja} (${jam})`.slice(0, 50),
        },
      ],
    };

    const auth = Buffer.from(SERVER_KEY + ':').toString('base64');
    const r = await fetch(SNAP_URL, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Accept: 'application/json',
        Authorization: `Basic ${auth}`,
      },
      body: JSON.stringify(payload),
    });

    const data = await r.json();
        if (!r.ok) {
          console.log('Midtrans menjawab:', r.status, JSON.stringify(data));
          return res.status(r.status).json(data);
        }
    res.json({ token: data.token, redirect_url: data.redirect_url });
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

app.listen(3000, '0.0.0.0', () => console.log('Server jalan di port 3000'));