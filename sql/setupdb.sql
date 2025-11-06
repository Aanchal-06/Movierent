-- This schema is based on your presentation's "Implementation" slides
DROP DATABASE IF EXISTS movie_rental_db;
CREATE DATABASE movie_rental_db;
USE movie_rental_db;

-- Disable foreign key checks to allow dropping tables in any order
SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS Payments;
DROP TABLE IF EXISTS Rentals;
DROP TABLE IF EXISTS Movies;
DROP TABLE IF EXISTS Users;
SET FOREIGN_KEY_CHECKS = 1;

-- Based on slide
CREATE TABLE Users (
    UserID INT AUTO_INCREMENT PRIMARY KEY,
    Email VARCHAR(255) NOT NULL UNIQUE,
    PasswordHash VARCHAR(255) NOT NULL,
    Name VARCHAR(100) NOT NULL,
    City VARCHAR(100),
    MembershipType ENUM('Free', 'Premium') DEFAULT 'Free',
    CreatedAt DATETIME DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- Based on slide
CREATE TABLE Movies (
    MovieID INT AUTO_INCREMENT PRIMARY KEY,
    Title VARCHAR(255) NOT NULL,
    Genre VARCHAR(50) NOT NULL,
    ReleaseYear SMALLINT,
    DurationMinutes SMALLINT,
    Availability ENUM('Yes', 'No') DEFAULT 'Yes',
    Rating DECIMAL(2,1),
    CreatedAt DATETIME DEFAULT CURRENT_TIMESTAMP,
    -- This index is CRITICAL for your Query Optimization unit
    INDEX idx_genre (Genre),
    INDEX idx_title (Title)
) ENGINE=InnoDB;

-- Based on slide
CREATE TABLE Rentals (
    RentalID INT AUTO_INCREMENT PRIMARY KEY,
    UserID INT NOT NULL,
    MovieID INT NOT NULL,
    RentalDate DATETIME NOT NULL DEFAULT (CURRENT_DATE),
    DueDate DATE NOT NULL,
    ReturnDate DATE DEFAULT NULL,
    Status ENUM('Active', 'Returned', 'Late', 'Cancelled') DEFAULT 'Active',
    -- Foreign keys with cascade rules from your slide
    CONSTRAINT fk_rentals_user FOREIGN KEY (UserID) REFERENCES Users(UserID) ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_rentals_movie FOREIGN KEY (MovieID) REFERENCES Movies(MovieID) ON DELETE RESTRICT ON UPDATE CASCADE,
    INDEX idx_user_rentals (UserID),
    INDEX idx_movie_rentals (MovieID)
) ENGINE=InnoDB;

-- Based on slide
CREATE TABLE Payments (
    PaymentID INT AUTO_INCREMENT PRIMARY KEY,
    RentalID INT NOT NULL,
    Amount DECIMAL(10,2) NOT NULL CHECK (Amount > 0),
    Mode ENUM('Card', 'UPI', 'Wallet', 'NetBanking', 'Cash') DEFAULT 'Card',
    PaymentDate DATETIME DEFAULT CURRENT_TIMESTAMP,
    Status ENUM('Successful', 'Failed', 'Pending') DEFAULT 'Successful',
    CONSTRAINT fk_payments_rental FOREIGN KEY (RentalID) REFERENCES Rentals(RentalID) ON DELETE CASCADE ON UPDATE CASCADE,
    INDEX idx_payment_rental (RentalID)
) ENGINE=InnoDB;

-- Insert Sample Data (based on slides)
INSERT INTO Users (Email, PasswordHash, Name, City, MembershipType)
VALUES
('aanchal@example.com', '$2b$...', 'Aanchal', 'Pune', 'Premium'),
('riya@example.com', '$2b$...', 'Riya', 'Mumbai', 'Free'),
('anan@example.com', '$2b$...', 'Anan', 'Delhi', 'Premium');

INSERT INTO Movies (Title, Genre, ReleaseYear, DurationMinutes, Availability, Rating)
VALUES
('Inception', 'Sci-Fi', 2010, 148, 'Yes', 8.8),
('The Dark Knight', 'Action', 2008, 152, 'Yes', 9.0),
('Parasite', 'Thriller', 2019, 132, 'Yes', 8.6),
('The Godfather', 'Drama', 1972, 175, 'Yes', 9.2),
('Action Movie X', 'Action', 2021, 110, 'Yes', 6.5);

-- Based on slide
INSERT INTO Rentals (UserID, MovieID, RentalDate, DueDate, Status)
VALUES
(1, 1, DATE_SUB(CURDATE(), INTERVAL 10 DAY), DATE_ADD(DATE_SUB(CURDATE(), INTERVAL 10 DAY), INTERVAL 7 DAY), 'Late'),
(2, 2, DATE_SUB(CURDATE(), INTERVAL 2 DAY), DATE_ADD(DATE_SUB(CURDATE(), INTERVAL 2 DAY), INTERVAL 7 DAY), 'Active');

INSERT INTO Payments (RentalID, Amount, Mode, Status)
VALUES
(1, 120.00, 'Card', 'Successful'),
(2, 80.00, 'UPI', 'Successful');

-- Update availability for the rented movies
-- This state will be managed by triggers going forward
UPDATE Movies SET Availability = 'No' WHERE MovieID IN (1, 2);

SELECT 'Schema v2 (from PPT) created successfully!' AS Status;

USE movie_rental_db;
DELIMITER $$

-- VIEWS (from slide)
CREATE OR REPLACE VIEW UserRentalView AS
SELECT R.RentalID, U.UserID, U.Name AS UserName, M.MovieID, M.Title AS MovieTitle,
       R.RentalDate, R.DueDate, R.ReturnDate, R.Status
FROM Rentals R
JOIN Users U ON R.UserID = U.UserID
JOIN Movies M ON R.MovieID = M.MovieID;
$$

CREATE OR REPLACE VIEW MoviePopularity AS
SELECT M.MovieID, M.Title, M.Genre, COUNT(R.RentalID) AS RentalCount
FROM Movies M
LEFT JOIN Rentals R ON M.MovieID = R.MovieID
GROUP BY M.MovieID, M.Title, M.Genre;
$$

-- FUNCTION (from slide)
DROP FUNCTION IF EXISTS CalculateLateFee;
$$
CREATE FUNCTION CalculateLateFee(daysLate INT) RETURNS DECIMAL(8,2)
DETERMINISTIC
BEGIN
    RETURN CASE
        WHEN daysLate <= 0 THEN 0
        ELSE daysLate * 10  -- Assuming 10 per day as per slide logic
    END;
END$$

-- TRIGGERS (from slides)
DROP TRIGGER IF EXISTS trg_rental_insert;
$$
CREATE TRIGGER trg_rental_insert
AFTER INSERT ON Rentals
FOR EACH ROW
BEGIN
    UPDATE Movies SET Availability = 'No' WHERE MovieID = NEW.MovieID;
END$$

DROP TRIGGER IF EXISTS trg_rental_update;
$$
CREATE TRIGGER trg_rental_update
AFTER UPDATE ON Rentals
FOR EACH ROW
BEGIN
    -- When a movie is returned (ReturnDate is set)
    IF OLD.ReturnDate IS NULL AND NEW.ReturnDate IS NOT NULL THEN
        UPDATE Movies SET Availability = 'Yes' WHERE MovieID = NEW.MovieID;
        -- Also ensure the status is 'Returned'
        IF NEW.Status != 'Returned' THEN
             UPDATE Rentals SET Status = 'Returned' WHERE RentalID = NEW.RentalID;
        END IF;
    END IF;
END$$

DROP TRIGGER IF EXISTS trg_payment_delete;
$$
CREATE TRIGGER trg_payment_delete
BEFORE DELETE ON Payments
FOR EACH ROW
BEGIN
    -- This trigger demonstrates a business rule from your slides
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Deletion of payments is not allowed via direct DELETE.';
END$$

-- PROCEDURE (TRANSACTIONAL RENTAL) (from slide)
DROP PROCEDURE IF EXISTS ProcessRental;
$$
CREATE PROCEDURE ProcessRental(IN p_userID INT, IN p_movieID INT, IN p_amount DECIMAL(8,2), IN p_mode VARCHAR(20))
BEGIN
    DECLARE v_rentalID INT;
    DECLARE v_dueDate DATE;
    DECLARE v_isAvailable ENUM('Yes', 'No');

    -- This handler implements Atomicity (from your ACID unit)
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Error processing rental. Transaction rolled back.';
    END;

    -- Check for stock (Concurrency-safe)
    SELECT Availability INTO v_isAvailable
    FROM Movies
    WHERE MovieID = p_movieID
    FOR UPDATE; -- This locks the row

    IF v_isAvailable = 'No' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Movie is out of stock.';
    END IF;

    START TRANSACTION;
    
    SET v_dueDate = DATE_ADD(CURDATE(), INTERVAL 7 DAY);
    
    -- Insert into Rentals
    INSERT INTO Rentals (UserID, MovieID, RentalDate, DueDate, Status)
    VALUES (p_userID, p_movieID, CURDATE(), v_dueDate, 'Active');
    
    SET v_rentalID = LAST_INSERT_ID();
    
    -- Insert into Payments
    INSERT INTO Payments (RentalID, Amount, Mode, Status)
    VALUES (v_rentalID, p_amount, p_mode, 'Successful');
    
    -- The insert trigger 'trg_rental_insert' will automatically handle updating the movie availability
    
    COMMIT;
END$$

-- PROCEDURE (GET USER RENTALS) (from slide)
DROP PROCEDURE IF EXISTS GetUserRentals;
$$
CREATE PROCEDURE GetUserRentals(IN p_userID INT)
BEGIN
    SELECT R.RentalID, M.Title, R.RentalDate, R.DueDate, R.ReturnDate, R.Status
    FROM Rentals R
    JOIN Movies M ON R.MovieID = M.MovieID
    WHERE R.UserID = p_userID
    ORDER BY R.RentalDate DESC;
END$$

-- *** CURSOR EXAMPLE *** (from slides)
DROP PROCEDURE IF EXISTS ProcessLateFees;
$$
CREATE PROCEDURE ProcessLateFees()
BEGIN
    -- 1. Declare variables
    DECLARE done INT DEFAULT FALSE;
    DECLARE r_id INT;
    DECLARE days_late INT;
    DECLARE fee DECIMAL(8, 2);
    
    -- 2. Declare the Cursor
    DECLARE cur_late_rentals CURSOR FOR
        SELECT RentalID, DATEDIFF(CURDATE(), DueDate)
        FROM Rentals
        WHERE Status = 'Late' AND ReturnDate IS NULL;
        
    -- 3. Declare the 'not found' handler
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = TRUE;
    
    -- (Optional: Create a table to log fees)
    CREATE TABLE IF NOT EXISTS LateFeeLog (
        LogID INT AUTO_INCREMENT PRIMARY KEY,
        RentalID INT,
        FeeApplied DECIMAL(8,2),
        LogDate TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    );

    -- 4. Open the Cursor
    OPEN cur_late_rentals;
    
    read_loop: LOOP
        -- 5. Fetch data from cursor into variables
        FETCH cur_late_rentals INTO r_id, days_late;
        
        IF done THEN
            LEAVE read_loop;
        END IF;
        
        -- 6. Process the data
        SET fee = CalculateLateFee(days_late);
        
        IF fee > 0 THEN
            -- Log the fee (or you could update a payments table)
            INSERT INTO LateFeeLog (RentalID, FeeApplied)
            VALUES (r_id, fee);
        END IF;
        
    END LOOP;
    
    -- 7. Close the Cursor
    CLOSE cur_late_rentals;
    
    SELECT 'Late fee processing complete.' AS Status;
END$$

DELIMITER ;