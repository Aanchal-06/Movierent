/*
 * setup_db.sql
 * This is the complete, integrated database script.
 * It builds all 4 tables AND all the advanced features.
 * Run this file once.
 */

-- ----------------------------
-- Part 1: Create Database and Tables
-- (Unit 1: ER to Table, Unit 3: Normalization, Unit 4: DDL, Constraints)
-- ----------------------------
DROP DATABASE IF EXISTS movie_rental_db;
CREATE DATABASE movie_rental_db;
USE movie_rental_db;

-- Table structure for Movie
CREATE TABLE Movie (
    Movie_ID INT PRIMARY KEY AUTO_INCREMENT,
    Title VARCHAR(255) NOT NULL,
    Genre VARCHAR(100),
    ReleaseYear INT,
    RentalRate DECIMAL(5, 2) NOT NULL,
    StockQuantity INT NOT NULL,
    CONSTRAINT CHK_RentalRate CHECK (RentalRate > 0),
    CONSTRAINT CHK_StockQuantity CHECK (StockQuantity >= 0)
);

-- Table structure for User
CREATE TABLE User (
    User_ID INT PRIMARY KEY AUTO_INCREMENT,
    FirstName VARCHAR(100) NOT NULL,
    LastName VARCHAR(100),
    Email VARCHAR(255) NOT NULL,
    PasswordHash VARCHAR(255) NOT NULL,
    JoinDate DATE,
    CONSTRAINT UQ_Email UNIQUE (Email)
);

-- Table structure for Rental
CREATE TABLE Rental (
    Rental_ID INT PRIMARY KEY AUTO_INCREMENT,
    User_ID_FK INT NOT NULL,
    Movie_ID_FK INT NOT NULL,
    RentalDate TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    DueDate DATE,
    ReturnDate DATE,
    -- Unit 4: Referential Integrity Constraints
    CONSTRAINT FK_Rental_User FOREIGN KEY (User_ID_FK) REFERENCES User(User_ID),
    CONSTRAINT FK_Rental_Movie FOREIGN KEY (Movie_ID_FK) REFERENCES Movie(Movie_ID)
);

-- Table structure for Payment
CREATE TABLE Payment (
    Payment_ID INT PRIMARY KEY AUTO_INCREMENT,
    Rental_ID_FK INT NOT NULL,
    Amount DECIMAL(8, 2) NOT NULL,
    PaymentDate TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PaymentStatus VARCHAR(50) DEFAULT 'Completed',
    CONSTRAINT FK_Payment_Rental FOREIGN KEY (Rental_ID_FK) REFERENCES Rental(Rental_ID),
    CONSTRAINT CHK_PaymentStatus CHECK (PaymentStatus IN ('Completed', 'Pending', 'Failed'))
);

-- ----------------------------
-- Part 2: Insert Sample Data
-- ----------------------------
INSERT INTO Movie (Title, Genre, ReleaseYear, RentalRate, StockQuantity)
VALUES
('3 Idiots', 'Comedy/Drama', 2009, 50.00, 10),
('Dangal', 'Biographical/Sport', 2016, 55.00, 8),
('Baahubali 2', 'Action/Fantasy', 2017, 60.00, 12),
('Parasite', 'Thriller', 2019, 65.00, 1); -- Only one copy!

INSERT INTO User (FirstName, LastName, Email, PasswordHash, JoinDate)
VALUES
('Aarav', 'Patel', 'aarav@example.com', 'hash123', '2025-01-10'),
('Priya', 'Singh', 'priya@example.com', 'hash456', '2025-02-15'),
('Rohan', 'Verma', 'rohan@example.com', 'hash789', '2025-03-01');

INSERT INTO Rental (User_ID_FK, Movie_ID_FK, DueDate, ReturnDate)
VALUES
(1, 2, '2025-10-20', '2025-10-19'), -- Aarav rented Dangal
(2, 1, '2025-10-22', NULL);        -- Priya rented 3 Idiots

INSERT INTO Payment (Rental_ID_FK, Amount, PaymentStatus)
VALUES
(1, 55.00, 'Completed'),
(2, 50.00, 'Completed');

-- ----------------------------
-- Part 3: Create Advanced Features
-- (Units 2, 4, and 5)
-- ----------------------------

-- Unit 4: VIEW
CREATE VIEW Available_Movies AS
    SELECT Movie_ID, Title, Genre, RentalRate, StockQuantity
    FROM Movie
    WHERE StockQuantity > 0;

-- Unit 4: PL/SQL FUNCTION
DELIMITER $$
CREATE FUNCTION Calculate_Late_Fee(
    p_Rental_ID INT
)
RETURNS DECIMAL(5, 2)
DETERMINISTIC
BEGIN
    DECLARE v_LateFee DECIMAL(5, 2) DEFAULT 0.00;
    DECLARE v_DueDate DATE;
    DECLARE v_ReturnDate DATE;
    DECLARE v_DaysLate INT DEFAULT 0;
    
    SELECT DueDate, ReturnDate INTO v_DueDate, v_ReturnDate
    FROM Rental
    WHERE Rental_ID = p_Rental_ID;
    
    IF v_ReturnDate IS NOT NULL AND v_ReturnDate > v_DueDate THEN
        SET v_DaysLate = DATEDIFF(v_ReturnDate, v_DueDate);
        SET v_LateFee = v_DaysLate * 15.00; -- 15.00 per day late fee
    END IF;
    
    RETURN v_LateFee;
END$$
DELIMITER ;

-- Unit 4: PL/SQL TRIGGER (After Insert)
DELIMITER $$
CREATE TRIGGER After_Rental_Insert
AFTER INSERT ON Rental
FOR EACH ROW
BEGIN
    UPDATE Movie
    SET StockQuantity = StockQuantity - 1
    WHERE Movie_ID = NEW.Movie_ID_FK;
END$$
DELIMITER ;

-- Unit 4: PL/SQL TRIGGER (After Update)
DELIMITER $$
CREATE TRIGGER After_Rental_Update
AFTER UPDATE ON Rental
FOR EACH ROW
BEGIN
    -- Check if the movie is being returned (was NULL, now has a date)
    IF OLD.ReturnDate IS NULL AND NEW.ReturnDate IS NOT NULL THEN
        UPDATE Movie
        SET StockQuantity = StockQuantity + 1
        WHERE Movie_ID = NEW.Movie_ID_FK;
    END IF;
END$$
DELIMITER ;

-- Unit 4 & 5: STORED PROCEDURE with TRANSACTION
DELIMITER $$
CREATE PROCEDURE Rent_Movie(
    IN p_UserID INT,
    IN p_MovieID INT
)
BEGIN
    DECLARE v_Stock INT;
    DECLARE v_RentalRate DECIMAL(5, 2);
    DECLARE v_NewRentalID INT;

    -- Unit 5: Transaction Management
    START TRANSACTION;
    
    BEGIN
        -- Error handler
        DECLARE EXIT HANDLER FOR SQLEXCEPTION
        BEGIN
            -- Unit 5: ACID (Rollback)
            ROLLBACK;
            RESIGNAL;
        END;

        -- Unit 5: Concurrency Control (Locking)
        -- This lock prevents two users from renting the last copy
        SELECT StockQuantity, RentalRate INTO v_Stock, v_RentalRate
        FROM Movie
        WHERE Movie_ID = p_MovieID
        FOR UPDATE;
        
        IF v_Stock <= 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Movie is out of stock.';
        ELSE
            -- Create the rental
            INSERT INTO Rental (User_ID_FK, Movie_ID_FK, DueDate)
            VALUES (p_UserID, p_MovieID, CURDATE() + INTERVAL 7 DAY);
            
            SET v_NewRentalID = LAST_INSERT_ID();
            
            -- Create the payment
            INSERT INTO Payment (Rental_ID_FK, Amount, PaymentStatus)
            VALUES (v_NewRentalID, v_RentalRate, 'Completed');
            
            -- (The After_Rental_Insert trigger fires here automatically)
        END IF;

    -- Unit 5: ACID Properties (Commit)
    COMMIT;
    
    END;
END$$
DELIMITER ;

SELECT 'Full database, all tables, and all procedures created successfully!' AS Status;