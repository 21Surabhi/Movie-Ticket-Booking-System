// backend/server.js
require('dotenv').config();
const express = require('express');
const mysql = require('mysql2/promise');
const cors = require('cors');

const app = express();
app.use(cors());
app.use(express.json());

const pool = mysql.createPool({
  host: process.env.DB_HOST || 'localhost',
  user: process.env.DB_USER || 'root',
  password: process.env.DB_PASS || '',
  database: process.env.DB_NAME || 'Movie_Ticket_Booking_System',
  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0
});

/* ===== Basic health ===== */
app.get('/api/health', (req, res) => res.json({ ok: true }));

/* ===== SHOWTIMES (includes screen capacity) ===== */
app.get('/api/showtimes', async (req, res) => {
  try {
    const [rows] = await pool.query(`
      SELECT st.showtime_id,
             st.show_date_time,
             st.price,
             m.movie_id,
             m.title,
             sc.screen_id,
             sc.screen_no,
             sc.capacity,
             t.theatre_id,
             t.name AS theatre_name
      FROM Showtime st
      JOIN Movie m ON st.movie_id = m.movie_id
      JOIN Screen sc ON st.screen_id = sc.screen_id
      JOIN Theatre t ON sc.theatre_id = t.theatre_id
      ORDER BY st.show_date_time;
    `);
    res.json(rows);
  } catch (err) {
    console.error('GET /api/showtimes error:', err);
    res.status(500).json({ error: 'DB error retrieving showtimes' });
  }
});

/* ===== SEATS - returns booked seat rows (we generate full seat map on frontend) ===== */
app.get('/api/seats/:screen_id', async (req, res) => {
  const screenId = parseInt(req.params.screen_id, 10);
  try {
    const [rows] = await pool.query(
      `SELECT seat_ID, screen_ID, booking_ID, seat_status FROM Seats WHERE screen_ID = ? ORDER BY seat_ID;`,
      [screenId]
    );
    res.json(rows);
  } catch (err) {
    console.error('GET /api/seats error', err);
    res.status(500).json({ error: 'DB error retrieving seats' });
  }
});

/* ===== BOOKING endpoint (transactional) ===== */
app.post('/api/book', async (req, res) => {
  const { customer_id, showtime_id, screen_id, seats, total_amount } = req.body;
  if (!customer_id || !Array.isArray(seats) || seats.length === 0) {
    return res.status(400).json({ error: 'Missing parameters' });
  }
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [ins] = await conn.query(`INSERT INTO Booking (customer_id) VALUES (?)`, [customer_id]);
    const bookingId = ins.insertId;

    for (const seatId of seats) {
      await conn.query(
        `INSERT INTO Seats (seat_ID, screen_ID, booking_ID, seat_status)
         VALUES (?, ?, ?, 'booked')`,
        [seatId, screen_id, bookingId]
      );
    }

    if (typeof total_amount !== 'undefined') {
      await conn.query(
        `INSERT INTO Payment (booking_id, method, amount, status)
         VALUES (?, 'UPI', ?, 'Pending')`,
        [bookingId, total_amount]
      );
    }

    await conn.commit();
    res.json({ success: true, booking_id: bookingId });
  } catch (err) {
    await conn.rollback();
    console.error('POST /api/book error', err);
    res.status(500).json({ error: 'Booking failed', details: err.message });
  } finally {
    conn.release();
  }
});

/* ===== PAYMENT endpoint ===== */
app.post('/api/payment', async (req, res) => {
  const { booking_id, method, amount } = req.body;
  if (!booking_id || !method || typeof amount === 'undefined') {
    return res.status(400).json({ error: 'Missing parameters' });
  }
  try {
    const [ins] = await pool.query(
      `INSERT INTO Payment (booking_id, method, amount, status)
       VALUES (?, ?, ?, 'Pending')`,
      [booking_id, method, amount]
    );
    res.json({ success: true, payment_id: ins.insertId });
  } catch (err) {
    console.error('POST /api/payment error', err);
    res.status(500).json({ error: 'Payment insert failed', details: err.message });
  }
});

/* ===== CUSTOMER BOOKINGS (calls stored proc or fallback) ===== */
app.get('/api/customer/:id/bookings', async (req, res) => {
  const cust = parseInt(req.params.id, 10);
  try {
    const [rows] = await pool.query(`CALL show_customer_bookings(?)`, [cust]);
    if (Array.isArray(rows)) res.json(rows[0] || rows);
    else res.json(rows);
  } catch (err) {
    console.error('GET /api/customer/:id/bookings error', err);
    // fallback join
    try {
      const [rows2] = await pool.query(`
        SELECT B.booking_id, M.title, S.show_date_time, T.name AS theatre, SC.screen_no
        FROM Booking B
        JOIN Seats ST ON B.booking_id = ST.booking_ID
        JOIN Screen SC ON ST.screen_ID = SC.screen_ID
        JOIN Theatre T ON SC.theatre_id = T.theatre_id
        JOIN Showtime S ON SC.screen_ID = S.screen_ID
        JOIN Movie M ON S.movie_id = M.movie_id
        WHERE B.customer_id = ?
        GROUP BY B.booking_id
        ORDER BY S.show_date_time;
      `, [cust]);
      res.json(rows2);
    } catch (err2) {
      console.error('fallback bookings error', err2);
      res.status(500).json({ error: 'Could not fetch customer bookings' });
    }
  }
});

/* ===== DELETE booking (cancel) ===== */
app.delete('/api/booking/:id', async (req, res) => {
  const bookingId = parseInt(req.params.id, 10);
  if (!bookingId) return res.status(400).json({ error: 'Invalid booking id' });
  try {
    const [result] = await pool.query(`DELETE FROM Booking WHERE booking_id = ?`, [bookingId]);
    if (result.affectedRows === 0) {
      return res.status(404).json({ error: 'Booking not found' });
    }
    return res.json({ success: true, booking_id: bookingId });
  } catch (err) {
    console.error('DELETE /api/booking/:id error', err);
    return res.status(500).json({ error: 'Failed to delete booking', details: err.message });
  }
});

/* ===== NEW: CUSTOMER endpoints ===== */

/**
 * GET /api/customer/:id
 * returns the row from Customer table
 */
app.get('/api/customer/:id', async (req, res) => {
  const id = parseInt(req.params.id, 10);
  if (!id) return res.status(400).json({ error: 'Invalid id' });
  try {
    const [rows] = await pool.query(`SELECT customer_id, email, first_name, last_name FROM Customer WHERE customer_id = ?`, [id]);
    if (!rows || rows.length === 0) return res.status(404).json({ error: 'Customer not found' });
    res.json(rows[0]);
  } catch (err) {
    console.error('GET /api/customer/:id error', err);
    res.status(500).json({ error: 'DB error fetching customer' });
  }
});

/**
 * GET /api/customer/:id/phones
 * returns phone numbers for the customer
 */
app.get('/api/customer/:id/phones', async (req, res) => {
  const id = parseInt(req.params.id, 10);
  if (!id) return res.status(400).json({ error: 'Invalid id' });
  try {
    const [rows] = await pool.query(`SELECT phone_num FROM PhoneNumber WHERE customer_id = ? ORDER BY phone_num`, [id]);
    res.json(rows.map(r => r.phone_num));
  } catch (err) {
    console.error('GET /api/customer/:id/phones error', err);
    res.status(500).json({ error: 'DB error fetching phones' });
  }
});

/**
 * PUT /api/customer/:id
 * body: { email, first_name, last_name, phones: [ '123', '456' ] }
 * updates Customer and replaces PhoneNumber entries (transactionally)
 */
app.put('/api/customer/:id', async (req, res) => {
  const id = parseInt(req.params.id, 10);
  if (!id) return res.status(400).json({ error: 'Invalid id' });

  const { email, first_name, last_name, phones } = req.body;
  if (!email) return res.status(400).json({ error: 'Email is required' });

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    // Update customer
    await conn.query(
      `UPDATE Customer SET email = ?, first_name = ?, last_name = ? WHERE customer_id = ?`,
      [email, first_name || null, last_name || null, id]
    );

    // Replace phone numbers: delete existing and insert new if any
    await conn.query(`DELETE FROM PhoneNumber WHERE customer_id = ?`, [id]);
    if (Array.isArray(phones) && phones.length > 0) {
      const insertVals = phones.map(p => [id, p]);
      await conn.query(`INSERT INTO PhoneNumber (customer_id, phone_num) VALUES ?`, [insertVals]);
    }

    await conn.commit();
    res.json({ success: true, customer_id: id });
  } catch (err) {
    await conn.rollback();
    console.error('PUT /api/customer/:id error', err);
    res.status(500).json({ error: 'Failed to update customer', details: err.message });
  } finally {
    conn.release();
  }
});

/* ===== catch-all / server start ===== */
const PORT = process.env.PORT || 4000;
app.listen(PORT, () => console.log(`✅ Server running on port ${PORT}`));
