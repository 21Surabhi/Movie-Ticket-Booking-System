DROP DATABASE IF EXISTS Movie_Ticket_Booking_System;
CREATE DATABASE Movie_Ticket_Booking_System;
USE Movie_Ticket_Booking_System;

/* =========================
   TABLES
   ========================= */

CREATE TABLE Customer (
    customer_id INT PRIMARY KEY AUTO_INCREMENT,
    email VARCHAR(100) UNIQUE NOT NULL,
    password VARCHAR(100) NOT NULL,
    first_name VARCHAR(50),
    last_name VARCHAR(50)
);

CREATE TABLE PhoneNumber (
    customer_id INT,
    phone_num VARCHAR(15),
    PRIMARY KEY (customer_id, phone_num),
    FOREIGN KEY (customer_id) REFERENCES Customer(customer_id)
        ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE Movie (
    movie_id INT PRIMARY KEY AUTO_INCREMENT,
    title VARCHAR(150) NOT NULL,
    description TEXT,
    genre VARCHAR(50),
    duration INT CHECK (duration > 0),
    rating DECIMAL(2,1),
    release_date DATE
);

CREATE TABLE Theatre (
    theatre_id INT PRIMARY KEY AUTO_INCREMENT,
    name VARCHAR(100) NOT NULL,
    city VARCHAR(50),
    street VARCHAR(100)
);

CREATE TABLE Screen (
    screen_id INT PRIMARY KEY AUTO_INCREMENT,
    screen_no INT,
    theatre_id INT,
    capacity INT,
    FOREIGN KEY (theatre_id) REFERENCES Theatre(theatre_id)
        ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE Booking (
    booking_id INT PRIMARY KEY AUTO_INCREMENT,
    customer_id INT,
    FOREIGN KEY (customer_id) REFERENCES Customer(customer_id)
        ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE Seats (
    seat_ID INT,
    screen_ID INT,
    booking_ID INT,
    seat_status VARCHAR(20) CHECK (seat_status IN ('available', 'booked', 'reserved')),
    PRIMARY KEY (seat_ID, screen_ID, booking_ID),
    FOREIGN KEY (screen_ID) REFERENCES Screen(screen_ID)
        ON DELETE CASCADE ON UPDATE CASCADE,
    FOREIGN KEY (booking_ID) REFERENCES Booking(booking_ID)
        ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE Showtime (
    showtime_id INT PRIMARY KEY AUTO_INCREMENT,
    screen_id INT,
    movie_id INT,
    price DECIMAL(10,2),
    show_date_time DATETIME,
    FOREIGN KEY (screen_id) REFERENCES Screen(screen_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    FOREIGN KEY (movie_id) REFERENCES Movie(movie_id)
        ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE Payment (
    payment_id INT PRIMARY KEY AUTO_INCREMENT,
    booking_id INT,
    method ENUM('UPI','Card','Cash'),
    amount DECIMAL(10,2),
    status ENUM('Success','Pending','Failed'),
    date_time TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (booking_id) REFERENCES Booking(booking_id)
        ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE wants_to_see (
    customer_id INT,
    movie_id INT,
    PRIMARY KEY (customer_id, movie_id),
    FOREIGN KEY (customer_id) REFERENCES Customer(customer_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    FOREIGN KEY (movie_id) REFERENCES Movie(movie_id)
        ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE TABLE in_theatre (
    movie_id INT,
    theatre_id INT,
    PRIMARY KEY (movie_id, theatre_id),
    FOREIGN KEY (movie_id) REFERENCES Movie(movie_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    FOREIGN KEY (theatre_id) REFERENCES Theatre(theatre_id)
        ON DELETE CASCADE ON UPDATE CASCADE
);

/* =========================
   SEED DATA
   ========================= */

INSERT INTO Customer (email, password, first_name, last_name) VALUES
('joshitha@gmail.com', 'joshitha123', 'Joshitha', 'Thadi'),
('surabhi@gmail.com', 'surabhi456', 'Surabhi', 'Hegde');

INSERT INTO PhoneNumber (customer_id, phone_num) VALUES
(1, '9876543210'),
(2, '9988776655');

INSERT INTO Movie (title, description, genre, duration, rating, release_date) VALUES
('Inception', 'sci-fi thriller', 'Sci-Fi', 148, 8.8, '2010-07-16'),
('3 Idiots', 'college drama', 'Comedy/Drama', 170, 8.4, '2009-12-25');

INSERT INTO Theatre (name, city, street) VALUES
('PVR Koramangala', 'Bangalore', '100ft Road'),
('INOX Mall', 'Mumbai', 'Linking Road');

INSERT INTO Screen (screen_no, theatre_id, capacity) VALUES
(1, 1, 150),
(2, 2, 200);

INSERT INTO Showtime (screen_id, movie_id, price, show_date_time) VALUES
(1, 1, 250.00, '2025-10-05 18:30:00'),
(2, 2, 300.00, '2025-10-06 20:00:00');

INSERT INTO wants_to_see (customer_id, movie_id) VALUES
(1, 1),
(2, 2);

INSERT INTO in_theatre (movie_id, theatre_id) VALUES
(1, 1),
(2, 2);

/* =========================
   TRIGGERS + DEMOS
   ========================= */

DELIMITER $$

CREATE TRIGGER seat_booked_after_booking
AFTER INSERT ON Booking
FOR EACH ROW
BEGIN
    UPDATE Seats
    SET seat_status = 'booked'
    WHERE booking_ID = NEW.booking_id;
END $$

CREATE TRIGGER payment_status_auto
BEFORE INSERT ON Payment
FOR EACH ROW
BEGIN
    IF NEW.amount > 0 THEN
        SET NEW.status = 'Success';
    ELSE
        SET NEW.status = 'Failed';
    END IF;
END $$

CREATE TRIGGER seat_available_after_booking_delete
AFTER DELETE ON Booking
FOR EACH ROW
BEGIN
    UPDATE Seats
    SET seat_status = 'available'
    WHERE booking_ID = OLD.booking_id;
END $$

CREATE TRIGGER delete_payment_after_booking
AFTER DELETE ON Booking
FOR EACH ROW
BEGIN
    DELETE FROM Payment WHERE booking_id = OLD.booking_id;
END $$

DELIMITER ;

-- DEMO 1: payment_status_auto
INSERT INTO Booking (customer_id) VALUES (1);
SET @bk_trig := LAST_INSERT_ID();
INSERT INTO Payment (booking_id, method, amount, status) VALUES (@bk_trig, 'UPI', 0, 'Success');  
INSERT INTO Payment (booking_id, method, amount, status) VALUES (@bk_trig, 'Card', 300, 'Failed');
SELECT * FROM Payment WHERE booking_id = @bk_trig;

-- DEMO 2: seat_available_after_booking_delete + delete_payment_after_booking
INSERT INTO Booking (customer_id) VALUES (1);
SET @bk_del := LAST_INSERT_ID();
INSERT INTO Seats (seat_ID, screen_ID, booking_ID, seat_status) VALUES (500, 1, @bk_del, 'booked');
INSERT INTO Payment (booking_id, method, amount, status) VALUES (@bk_del, 'UPI', 250, 'Success');

SELECT 'Before Delete' AS note, seat_ID, screen_ID, booking_ID, seat_status
FROM Seats WHERE booking_ID = @bk_del;

SELECT 'Before Delete' AS note, payment_id, booking_id, method, amount, status
FROM Payment WHERE booking_ID = @bk_del;

DELETE FROM Booking WHERE booking_id = @bk_del;

SELECT 'After Delete' AS note, seat_ID, screen_ID, booking_ID, seat_status
FROM Seats WHERE booking_ID = @bk_del;

SELECT 'After Delete' AS note, payment_id, booking_id, method, amount, status
FROM Payment WHERE booking_ID = @bk_del;

/* =========================
   STORED PROCEDURES + DEMOS
   ========================= */

DELIMITER $$

CREATE PROCEDURE book_movie_seat(IN cust_id INT, IN seat_id INT, IN screen_id INT)
BEGIN
    DECLARE new_booking_id INT;
    INSERT INTO Booking (customer_id) VALUES (cust_id);
    SET new_booking_id = LAST_INSERT_ID();
    INSERT INTO Seats (seat_ID, screen_ID, booking_ID, seat_status)
    VALUES (seat_id, screen_id, new_booking_id, 'booked');
END $$

CREATE PROCEDURE cancel_booking(IN book_id INT)
BEGIN
    DELETE FROM Booking WHERE booking_id = book_id;
END $$

CREATE PROCEDURE add_movie_to_theatre(
    IN m_title VARCHAR(150),
    IN m_desc TEXT,
    IN m_genre VARCHAR(50),
    IN m_duration INT,
    IN m_rating DECIMAL(2,1),
    IN m_release_date DATE,
    IN t_id INT
)
BEGIN
    DECLARE new_movie_id INT;
    INSERT INTO Movie (title, description, genre, duration, rating, release_date)
    VALUES (m_title, m_desc, m_genre, m_duration, m_rating, m_release_date);
    SET new_movie_id = LAST_INSERT_ID();
    INSERT INTO in_theatre (movie_id, theatre_id)
    VALUES (new_movie_id, t_id);
END $$

CREATE PROCEDURE show_customer_bookings(IN cust_id INT)
BEGIN
    SELECT B.booking_id, M.title, S.show_date_time, T.name AS theatre
    FROM Booking B
    JOIN Seats ST ON B.booking_id = ST.booking_ID
    JOIN Screen SC ON ST.screen_ID = SC.screen_ID
    JOIN Theatre T ON SC.theatre_id = T.theatre_id
    JOIN Showtime S ON SC.screen_ID = S.screen_ID
    JOIN Movie M ON S.movie_id = M.movie_id
    WHERE B.customer_id = cust_id
    ORDER BY S.show_date_time;
END $$

DELIMITER ;

-- ✅ DEMO: book_movie_seat
CALL book_movie_seat(1, 999, 1);
SELECT * FROM Seats WHERE seat_ID = 999;

-- DEMO: cancel_booking
SELECT @cancel_bk := MAX(booking_id) FROM Booking;
CALL cancel_booking(@cancel_bk);
SELECT * FROM Booking WHERE booking_id = @cancel_bk;

-- DEMO: add_movie_to_theatre
CALL add_movie_to_theatre('DemoShow', 'Test movie', 'Action', 120, 7.8, '2024-01-01', 1);
SELECT m.movie_id, m.title, it.theatre_id
FROM Movie m JOIN in_theatre it ON m.movie_id = it.movie_id
WHERE m.title = 'DemoShow';

-- DEMO: show_customer_bookings
CALL show_customer_bookings(1);

/* =========================
   FUNCTIONS + DEMOS
   ========================= */

DELIMITER $$

CREATE FUNCTION get_available_seat_count(screen INT)
RETURNS INT
DETERMINISTIC
BEGIN
    DECLARE available_count INT;
    SELECT COUNT(*) INTO available_count
    FROM Seats
    WHERE screen_ID = screen AND seat_status = 'available';
    RETURN available_count;
END $$

CREATE FUNCTION theatre_revenue(t_id INT)
RETURNS DECIMAL(10,2)
DETERMINISTIC
BEGIN
    DECLARE total_revenue DECIMAL(10,2);
    SELECT COALESCE(SUM(P.amount), 0) INTO total_revenue
    FROM Payment P
    JOIN Booking B ON P.booking_id = B.booking_id
    JOIN Seats ST ON B.booking_id = ST.booking_ID
    JOIN Screen SC ON ST.screen_ID = SC.screen_ID
    WHERE SC.theatre_id = t_id AND P.status = 'Success';
    RETURN total_revenue;
END $$

CREATE FUNCTION is_seat_available(seat INT, screen INT)
RETURNS BOOLEAN
DETERMINISTIC
BEGIN
    DECLARE seat_count INT;
    SELECT COUNT(*) INTO seat_count
    FROM Seats
    WHERE seat_ID = seat AND screen_ID = screen AND seat_status = 'available';
    RETURN seat_count > 0;
END $$

CREATE FUNCTION total_bookings_for_movie(m_id INT)
RETURNS INT
DETERMINISTIC
BEGIN
    DECLARE total INT;
    SELECT COUNT(*) INTO total
    FROM Booking B
    JOIN Seats S ON B.booking_id = S.booking_ID
    JOIN Screen SC ON S.screen_ID = SC.screen_ID
    JOIN Showtime ST ON SC.screen_ID = ST.screen_ID
    WHERE ST.movie_id = m_id;
    RETURN total;
END $$

DELIMITER ;

-- DEMO: get_available_seat_count
SELECT get_available_seat_count(1) AS AvailableSeats;

-- DEMO: theatre_revenue
SELECT theatre_revenue(1) AS Theatre1_Revenue;

-- DEMO: is_seat_available
SELECT is_seat_available(999, 1) AS Seat999_Status;

-- DEMO: total_bookings_for_movie
SELECT @m := movie_id FROM Movie WHERE title='Inception' LIMIT 1;
SELECT total_bookings_for_movie(@m) AS InceptionBookings;