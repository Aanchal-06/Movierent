const express = require('express');
const mysql = require('mysql2');
const cors = require('cors');
const path = require('path');

const app = express();
const port = 3000;

// Middleware
app.use(cors());
app.use(express.json());
app.use(express.static(path.join(__dirname, 'public'))); // serve frontend

// Database connection
const db = mysql.createConnection({
  host: '127.0.0.1',
  user: 'root',
  password: 'root123',        // change this to your mysql password
  database: 'movie_rental_db',
  multipleStatements: true
});

db.connect(err => {
  if (err) {
    console.error('❌ Error connecting to MySQL:', err.stack);
    console.log('Did you run your SQL setup script?');
    return;
  }
  console.log('✅ Connected to MySQL as id', db.threadId);
});

// API endpoints

// 1. Get Available Movies from view
app.get('/api/movies', (req, res) => {
  const sql = "SELECT * FROM Available_Movies ORDER BY Title";
  db.query(sql, (err, results) => {
    if (err) {
      console.error('Error fetching movies:', err);
      return res.status(500).json({ error: err.message });
    }
    res.json(results);
  });
});

// 2. Get All Users (for Rent dropdown)
app.get('/api/users', (req, res) => {
  const sql = "SELECT User_ID, FirstName, LastName FROM User ORDER BY FirstName";
  db.query(sql, (err, results) => {
    if (err) {
      console.error('Error fetching users:', err);
      return res.status(500).json({ error: err.message });
    }
    res.json(results);
  });
});

// 3. Get Rental History (join Rental, User, Movie)
app.get('/api/rentals', (req, res) => {
  const sql = `
    SELECT r.Rental_ID, u.FirstName, m.Title, r.RentalDate, r.ReturnDate
    FROM Rental r
    JOIN User u ON r.User_ID_FK = u.User_ID
    JOIN Movie m ON r.Movie_ID_FK = m.Movie_ID
    ORDER BY r.RentalDate DESC
  `;
  db.query(sql, (err, results) => {
    if (err) {
      console.error('Error fetching rentals:', err);
      return res.status(500).json({ error: err.message });
    }
    res.json(results);
  });
});

// 4. Rent a Movie (calls stored procedure)
app.post('/api/rent', (req, res) => {
  const { userId, movieId } = req.body;
  const sql = "CALL Rent_Movie(?, ?)";
  db.query(sql, [userId, movieId], (err, result) => {
    if (err) {
      console.error('Error renting movie:', err.message);
      return res.status(400).json({ error: err.message });
    }
    res.json({ message: 'Movie rented successfully!' });
  });
});

// 5. Return a Movie (updates rental, triggers backend update)
app.put('/api/return/:rentalId', (req, res) => {
  const { rentalId } = req.params;
  const sql = "UPDATE Rentals SET ReturnDate = NOW(), Status = 'Returned' WHERE Rental_ID = ? AND ReturnDate IS NULL";
  db.query(sql, [rentalId], (err, result) => {
    if (err) {
      console.error('Error returning movie:', err);
      return res.status(500).json({ error: err.message });
    }
    if (result.affectedRows === 0) {
      return res.status(404).json({ error: 'Rental not found or already returned.' });
    }
    res.json({ message: 'Movie returned successfully!' });
  });
});

// Start server
app.listen(port, () => {
  console.log(`✅ Server running at http://localhost:${port}`);
  console.log(`Frontend served at http://localhost:${port}`);
});
