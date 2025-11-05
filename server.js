/*
 * server.js
 * This is our FULL backend server.
 * It connects to the database and creates all the API endpoints
 * that our 'Prime' themed frontend needs.
 */

const express = require('express');
const mysql = require('mysql2'); // Using mysql2, as specified in package.json
const cors = require('cors');
const path = require('path');

const app = express();
const port = 3000;

// --- Middleware ---

// Enable Cross-Origin Resource Sharing (so our frontend can talk to our backend)
app.use(cors());
// Enable Express to parse JSON in request bodies (for our 'rent' POST request)
app.use(express.json());
// Tell Express to serve all static files (like index.html) from the 'public' folder
app.use(express.static(path.join(__dirname, 'public')));

// --- Database Connection ---
// These are the details for our MySQL database
const db = mysql.createConnection({
    host: '127.0.0.1',       // Standard localhost address
    user: 'root',            // Your MySQL username (default is root)
    password: 'root123',     // <-- IMPORTANT: Make sure this is your MySQL password
    database: 'movie_rental_db', // The database we created
    // We enable 'multipleStatements' to handle complex procedures if needed,
    // though for this setup, calling procedures is cleaner.
    multipleStatements: true 
});

// Attempt to connect to the database
db.connect(err => {
    if (err) {
        console.error('❌ Error connecting to MySQL:', err.stack);
        console.log('---');
        console.log('Did you run `sql/setup_db.sql`?');
        console.log('Is your `password` in `server.js` correct?');
        console.log('---');
        return;
    }
    console.log('✅ Connected to MySQL as id', db.threadId);
});

// --- API Endpoints (The "Dynamic Simulation") ---

// 1. GET Available Movies (Syllabus: Unit 4 - VIEW)
// This API endpoint fetches all movies from the "Available_Movies" VIEW.
app.get('/api/movies', (req, res) => {
    // The SQL query is simple because the VIEW does all the work!
    const sql = "SELECT * FROM Available_Movies ORDER BY Title";
    
    db.query(sql, (err, results) => {
        if (err) {
            console.error('Error on /api/movies:', err);
            return res.status(500).json({ error: err.message });
        }
        res.json(results);
    });
});

// 2. GET All Users
// This populates the "Rent As:" dropdown on our frontend.
app.get('/api/users', (req, res) => {
    const sql = "SELECT User_ID, FirstName, LastName FROM User ORDER BY FirstName";
    
    db.query(sql, (err, results) => {
        if (err) {
            console.error('Error on /api/users:', err);
            return res.status(500).json({ error: err.message });
        }
        res.json(results);
    });
});

// 3. GET Rental History (Syllabus: Unit 2 - JOINS)
// This API endpoint uses a JOIN query to combine 3 tables.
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
            console.error('Error on /api/rentals:', err);
            return res.status(500).json({ error: err.message });
        }
        res.json(results);
    });
});

// 4. POST to Rent a Movie (Syllabus: Unit 4 & 5 - Stored Procedure, Transaction, Concurrency)
// This API endpoint calls our "Rent_Movie" Stored Procedure.
app.post('/api/rent', (req, res) => {
    const { userId, movieId } = req.body;
    
    // This is how you call a stored procedure in SQL
    const sql = "CALL Rent_Movie(?, ?)";
    
    db.query(sql, [userId, movieId], (err, result) => {
        if (err) {
            // This will catch and send back errors from our procedure (e.g., "Movie is out of stock.")
            console.error('Error on /api/rent (from procedure):', err.message);
            return res.status(400).json({ error: err.message });
        }
        res.json({ message: 'Movie rented successfully!' });
    });
});

// 5. PUT to Return a Movie (Syllabus: Unit 4 - TRIGGER)
// This API endpoint runs an UPDATE, which will automatically fire our "After_Rental_Update" trigger.
app.put('/api/return/:rentalId', (req, res) => {
    const { rentalId } = req.params;
    
    // This UPDATE is all we need. The TRIGGER does the work of restocking.
    const sql = "UPDATE Rental SET ReturnDate = NOW() WHERE Rental_ID = ? AND ReturnDate IS NULL";
    
    db.query(sql, [rentalId], (err, result) => {
        if (err) {
            console.error('Error on /api/return:', err);
            return res.status(500).json({ error: err.message });
        }
        if (result.affectedRows === 0) {
            // This handles if someone tries to return an already-returned movie
            return res.status(404).json({ error: 'Rental not found or already returned.' });
        }
        res.json({ message: 'Movie returned successfully!' });
    });
});

// --- Start the Server ---
app.listen(port, () => {
    console.log(`✅ Server running at http://localhost:${port}`);
    console.log(`Your frontend is now live at http://localhost:${port}`);
});