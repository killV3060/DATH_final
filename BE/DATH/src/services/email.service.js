const nodemailer = require('nodemailer');

// Set this up with .env variables
const transporter = nodemailer.createTransport({
  host: process.env.EMAIL_HOST,
  port: process.env.EMAIL_PORT,
  auth: {
    user: process.env.EMAIL_USER,
    pass: process.env.EMAIL_PASS,
  },
});

exports.sendVerificationEmail = async (toEmail, token) => {
  const verificationLink = `http://localhost:8080/api/auth/verify?token=${token}`;
  
  console.log('--- SENDING MOCK EMAIL ---');
  console.log(`TO: ${toEmail}`);
  console.log(`SUBJECT: Verify your C2C Account`);
  console.log(`BODY: Click here to verify: ${verificationLink}`);
  console.log('---------------------------');
  
  // Uncomment to send real email
  // await transporter.sendMail({
  //   from: '"C2C Admin" <noreply@c2c.com>',
  //   to: toEmail,
  //   subject: 'Verify your C2C Account',
  //   html: `<p>Please click here to verify your account:</p>
  //          <a href="${verificationLink}">${verificationLink}</a>`,
  // });
  
  return true;
};

exports.sendPasswordResetEmail = async (toEmail, token) => {
  // DucLV04 Edit
  const resetLink = `http://localhost:3000/reset-password?token=${token}`; // Frontend route to handle reset

  console.log('--- SENDING MOCK PASSWORD RESET EMAIL ---');
  console.log(`TO: ${toEmail}`);
  console.log(`SUBJECT: Reset your C2C Account password`);
  console.log(`BODY: Click here to reset your password: ${resetLink}`);
  console.log('-----------------------------------------');

  // Uncomment to send real email using transporter
  // await transporter.sendMail({
  //   from: '"C2C Admin" <noreply@c2c.com>',
  //   to: toEmail,
  //   subject: 'Reset your password',
  //   html: `<p>Please click here to reset your password:</p>
  //          <a href="${resetLink}">${resetLink}</a>`,
  // });

  return true;
};